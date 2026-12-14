export interface RowerData {
  strokeRate?: number;
  strokeCount?: number;
  averageStrokeRate?: number;
  totalDistance?: number;
  instantaneousPace?: number;
  averagePace?: number;
  instantaneousPower?: number;
  averagePower?: number;
  resistanceLevel?: number;
  totalEnergy?: number;
  energyPerHour?: number;
  energyPerMinute?: number;
  heartRate?: number;
  metabolicEquivalent?: number;
  elapsedTime?: number;
  remainingTime?: number;
}

export interface ResistanceRange { minimum: number; maximum: number; increment: number }
export type LogCallback = (direction: 'RX' | 'TX' | 'INFO', hex: string, note?: string) => void;
export interface RowerOptions {
  onData?: (data: RowerData) => void;
  onStatus?: (bytes: number[]) => void;
  onDisconnect?: () => void;
  onLog?: LogCallback;
  onMessage?: (message: string) => void;
}

export function parseRowerData(view: DataView): RowerData {
  if (view.byteLength < 2) throw new RangeError('Trame Rower Data tronquée (flags manquants)');
  const flags = view.getUint16(0, true);
  let i = 2;
  const need = (n: number) => {
    if (i + n > view.byteLength) throw new RangeError(`Trame Rower Data tronquée (octet ${i}, ${n} attendu)`);
  };
  const u8 = () => { need(1); return view.getUint8(i++); };
  const u16 = () => { need(2); const value = view.getUint16(i, true); i += 2; return value; };
  const s16 = () => { need(2); const value = view.getInt16(i, true); i += 2; return value; };
  const u24 = () => {
    need(3);
    const value = view.getUint8(i) | (view.getUint8(i + 1) << 8) | (view.getUint8(i + 2) << 16);
    i += 3;
    return value;
  };
  const data: RowerData = {};
  if (!(flags & (1 << 0))) { data.strokeRate = u8() * 0.5; data.strokeCount = u16(); }
  if (flags & (1 << 1)) data.averageStrokeRate = u8();
  if (flags & (1 << 2)) data.totalDistance = u24();
  if (flags & (1 << 3)) data.instantaneousPace = u16();
  if (flags & (1 << 4)) data.averagePace = u16();
  if (flags & (1 << 5)) data.instantaneousPower = s16();
  if (flags & (1 << 6)) data.averagePower = s16();
  if (flags & (1 << 7)) data.resistanceLevel = s16();
  if (flags & (1 << 8)) { data.totalEnergy = u16(); data.energyPerHour = u16(); data.energyPerMinute = u8(); }
  if (flags & (1 << 9)) data.heartRate = u8();
  if (flags & (1 << 10)) data.metabolicEquivalent = u8();
  if (flags & (1 << 11)) data.elapsedTime = u16();
  if (flags & (1 << 12)) data.remainingTime = u16();
  return data;
}

const FTMS = 0x1826;
const UUID = { rowerData: 0x2ad1, resistanceRange: 0x2ad6, controlPoint: 0x2ad9, status: 0x2ada };
const toHex = (bytes: ArrayLike<number>) => Array.from(bytes, b => b.toString(16).padStart(2, '0').toUpperCase()).join(' ');
const scaleKey = (id: string) => `kinostan-resistance-scale:${id}`;

export class RowerFTMS {
  onData?: (data: RowerData) => void;
  onStatus?: (bytes: number[]) => void;
  onDisconnect?: () => void;
  onLog?: LogCallback;
  onMessage?: (message: string) => void;
  device?: BluetoothDevice;
  range?: ResistanceRange;

  private dataChar?: BluetoothRemoteGATTCharacteristic;
  private statusChar?: BluetoothRemoteGATTCharacteristic;
  private cp?: BluetoothRemoteGATTCharacteristic;
  private controlGranted = false;
  private controlEnabled = false;
  private pending?: { opcode: number; resolve: (ok: boolean) => void; timer: number };
  private commandChain: Promise<void> = Promise.resolve();
  private refusals = 0;
  private scale?: 1 | 10;

  constructor(options: RowerOptions = {}) { Object.assign(this, options); }
  get connected() { return !!this.device?.gatt?.connected; }
  get controlAllowed() { return this.controlEnabled; }
  get manualResistance() { return this.refusals >= 5; }

  enableControl(enabled: boolean) {
    this.controlEnabled = enabled;
    if (!enabled) this.info('Contrôle de résistance désactivé.');
  }

  async connect(): Promise<void> {
    if (!navigator.bluetooth) throw new Error('Web Bluetooth est indisponible. Utilisez Chrome ou Edge sur HTTPS ou localhost.');
    const device = await navigator.bluetooth.requestDevice({
      filters: [{ services: [FTMS] }, { namePrefix: 'Domyos' }],
      optionalServices: [FTMS]
    });
    this.device = device;
    this.refusals = 0;
    this.controlGranted = false;
    this.scale = this.loadScale(device.id);
    device.addEventListener('gattserverdisconnected', this.onGattDisconnected);
    await this.attach(device);
  }

  private async attach(device: BluetoothDevice): Promise<void> {
    if (!device.gatt) throw new Error('Adaptateur Bluetooth GATT absent.');
    const server = await device.gatt.connect();
    const service = await server.getPrimaryService(FTMS);
    this.dataChar = await service.getCharacteristic(UUID.rowerData);
    this.statusChar = await service.getCharacteristic(UUID.status);
    this.cp = await service.getCharacteristic(UUID.controlPoint);
    this.dataChar.addEventListener('characteristicvaluechanged', this.handleData);
    this.statusChar.addEventListener('characteristicvaluechanged', this.handleStatus);
    this.cp.addEventListener('characteristicvaluechanged', this.handleControlResponse);
    await this.dataChar.startNotifications();
    await this.statusChar.startNotifications();
    await this.cp.startNotifications();
    try {
      this.range = await this.readRange(service);
      this.info(`Plage de résistance : ${this.range.minimum}–${this.range.maximum} (pas ${this.range.increment}).`);
    } catch (error) {
      this.range = undefined;
      this.info(`Plage de résistance indisponible : ${String(error)}`);
    }
    this.info(`Connecté à ${device.name ?? 'rameur FTMS'}.`);
  }

  private async readRange(service: BluetoothRemoteGATTService): Promise<ResistanceRange> {
    const value = await (await service.getCharacteristic(UUID.resistanceRange)).readValue();
    if (value.byteLength < 6) throw new RangeError('Caractéristique Resistance Range invalide (6 octets attendus).');
    this.log('RX', value, 'Resistance Range');
    return {
      minimum: value.getInt16(0, true) * 0.1,
      maximum: value.getInt16(2, true) * 0.1,
      increment: value.getInt16(4, true) * 0.1
    };
  }

  private handleData = (event: Event) => {
    const value = (event.target as BluetoothRemoteGATTCharacteristic).value;
    if (!value) return;
    this.log('RX', value, 'Rower Data');
    try { this.onData?.(parseRowerData(value)); }
    catch (error) { this.info(`Trame Rower Data invalide : ${String(error)}`); }
  };

  private handleStatus = (event: Event) => {
    const value = (event.target as BluetoothRemoteGATTCharacteristic).value;
    if (!value) return;
    this.log('RX', value, 'Fitness Machine Status');
    this.onStatus?.(Array.from(new Uint8Array(value.buffer, value.byteOffset, value.byteLength)));
  };

  private handleControlResponse = (event: Event) => {
    const value = (event.target as BluetoothRemoteGATTCharacteristic).value;
    if (!value) return;
    this.log('RX', value, 'Control Point indication');
    if (value.byteLength < 3 || value.getUint8(0) !== 0x80 || !this.pending || value.getUint8(1) !== this.pending.opcode) return;
    window.clearTimeout(this.pending.timer);
    const opcode = this.pending.opcode;
    const ok = value.getUint8(2) === 0x01;
    const resolve = this.pending.resolve;
    this.pending = undefined;
    if (ok) {
      if (opcode === 0x00) this.controlGranted = true;
      if (opcode === 0x04) this.refusals = 0;
    } else {
      if (opcode === 0x00) this.controlGranted = false;
      this.recordRefusal(`Commande 0x${opcode.toString(16).padStart(2, '0')} refusée`);
    }
    resolve(ok);
  };

  private onGattDisconnected = () => {
    this.controlGranted = false;
    this.controlEnabled = false;
    this.refusals = 0;
    if (this.pending) {
      window.clearTimeout(this.pending.timer);
      this.pending.resolve(false);
      this.pending = undefined;
    }
    this.info('Connexion Bluetooth interrompue; contrôle réinitialisé.');
    this.onDisconnect?.();
  };

  async disconnect(): Promise<void> {
    this.controlGranted = false;
    this.controlEnabled = false;
    this.device?.gatt?.disconnect();
    this.info('Déconnecté.');
  }

  async setResistance(level: number): Promise<void> {
    if (!this.controlEnabled) throw new Error('Cochez « Autoriser le contrôle de la résistance » avant toute commande.');
    if (!this.connected || !this.cp) throw new Error('Rameur déconnecté : aucune commande envoyée.');
    if (this.refusals >= 5) throw new Error('Résistance manuelle : cinq refus consécutifs, commandes suspendues.');
    if (!Number.isFinite(level)) throw new Error('Niveau de résistance invalide.');

    const task = async () => {
      if (!this.connected || !this.cp) throw new Error('Rameur déconnecté : aucune commande envoyée.');
      const range = this.range;
      const bounded = range ? Math.max(range.minimum, Math.min(range.maximum, level)) : Math.max(0, Math.min(100, level));
      if (!this.controlGranted && !await this.transact(0x00)) throw new Error('Demande de contrôle refusée.');
      // Start/Resume is advisory here: the FTMS control grant is the prerequisite to every command.
      await this.transact(0x07);
      if (this.refusals >= 5) throw new Error('Résistance manuelle : cinq refus consécutifs, commandes suspendues.');

      const candidates: (1 | 10)[] = this.scale ? [this.scale, this.scale === 1 ? 10 : 1]
        : range && range.maximum <= 32 ? [1, 10] : [10, 1];
      for (const scale of candidates) {
        if (this.refusals >= 5) break;
        const raw = Math.round(bounded * scale);
        const payload = new Uint8Array([0x04, raw & 0xff, (raw >> 8) & 0xff]);
        if (await this.transact(0x04, payload)) {
          this.scale = scale;
          this.saveScale(scale);
          this.info(`Résistance réglée (échelle ×${scale}).`);
          return;
        }
      }
      throw new Error(this.refusals >= 5 ? 'Résistance manuelle : commandes suspendues après cinq refus.' : 'Le rameur a refusé le niveau de résistance.');
    };
    const result = this.commandChain.then(task);
    this.commandChain = result.catch(() => undefined);
    return result;
  }

  private transact(opcode: number, bytes = new Uint8Array([opcode])): Promise<boolean> {
    if (!this.cp || !this.connected) return Promise.reject(new Error('Rameur déconnecté.'));
    if (this.pending) return Promise.reject(new Error('Une commande FTMS est déjà en attente.'));
    return new Promise((resolve, reject) => {
      const timer = window.setTimeout(() => {
        if (this.pending?.opcode !== opcode) return;
        this.pending = undefined;
        this.recordRefusal(`Délai dépassé pour la commande 0x${opcode.toString(16).padStart(2, '0')}`);
        resolve(false);
      }, 3000);
      this.pending = { opcode, resolve, timer };
      this.log('TX', bytes, `FTMS 0x${opcode.toString(16).padStart(2, '0')}`);
      this.cp!.writeValueWithResponse(bytes).catch(error => {
        if (this.pending?.opcode === opcode) {
          window.clearTimeout(timer);
          this.pending = undefined;
          reject(error);
        }
      });
    });
  }

  private recordRefusal(message: string) {
    this.refusals++;
    this.info(`${message} (${this.refusals}/5).`);
    if (this.refusals >= 5) this.info('Résistance manuelle : arrêt des commandes après cinq refus consécutifs.');
  }

  private loadScale(deviceId: string): 1 | 10 | undefined {
    try {
      const value = window.localStorage.getItem(scaleKey(deviceId));
      return value === '1' || value === '10' ? Number(value) as 1 | 10 : undefined;
    } catch { return undefined; }
  }
  private saveScale(scale: 1 | 10) {
    if (!this.device) return;
    try { window.localStorage.setItem(scaleKey(this.device.id), String(scale)); } catch { /* storage may be blocked */ }
  }

  private log(direction: 'RX' | 'TX', value: DataView | Uint8Array, note?: string) {
    const bytes = value instanceof DataView
      ? new Uint8Array(value.buffer, value.byteOffset, value.byteLength)
      : value;
    this.onLog?.(direction, toHex(bytes), note);
  }
  private info(message: string) { this.onLog?.('INFO', '', message); this.onMessage?.(message); }
}
