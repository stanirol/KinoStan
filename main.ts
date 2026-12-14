import './style.css';
import { RowerFTMS, type RowerData } from './rower-ftms';

const $ = <T extends HTMLElement>(id: string) => document.getElementById(id) as T;
const input = $('level-input') as HTMLInputElement;
const connectButton = $('connect') as HTMLButtonElement;
const bluetoothAvailable = 'bluetooth' in navigator && Boolean(navigator.bluetooth);
const bluetoothWarning = $('bluetooth-warning');
bluetoothWarning.toggleAttribute('hidden', bluetoothAvailable);
connectButton.disabled = !bluetoothAvailable;
const consent = $('control-enable') as HTMLInputElement;
const minus = $('minus') as HTMLButtonElement;
const plus = $('plus') as HTMLButtonElement;
const logBox = $('log');
const rower = new RowerFTMS({
  onData: renderData,
  onStatus: bytes => { addLog('INFO', bytes.map(value => value.toString(16).padStart(2, '0').toUpperCase()).join(' '), 'État FTMS reçu'); },
  onDisconnect: () => { consent.checked = false; updateControls(); setConnection(false, 'Connexion interrompue'); },
  onMessage: message => {
    $('status-detail').textContent = message;
    if (rower.connected) setConnection(true, message);
    if (rower.range) {
      input.min = String(rower.range.minimum);
      input.max = String(rower.range.maximum);
      input.step = String(rower.range.increment || 1);
      const current = Number(input.value);
      input.value = String(Math.max(rower.range.minimum, Math.min(rower.range.maximum, current)));
    }
    updateControls();
  },
  onLog: (direction, hex, note) => addLog(direction, hex, note)
});

function addLog(direction: string, hex: string, note?: string) {
  logBox.querySelector('.log-placeholder')?.remove();
  const row = document.createElement('div');
  row.className = `log-line ${direction.toLowerCase()}`;
  const time = new Date().toLocaleTimeString('fr-FR', { hour12: false });
  const timeEl = document.createElement('time'); timeEl.textContent = time;
  const directionEl = document.createElement('b'); directionEl.textContent = direction;
  const hexEl = document.createElement('code'); hexEl.textContent = hex || '—';
  const noteEl = document.createElement('span'); noteEl.textContent = note || '';
  row.append(timeEl, directionEl, hexEl, noteEl);
  logBox.append(row);
  while (logBox.childElementCount > 250) logBox.firstElementChild?.remove();
  logBox.scrollTop = logBox.scrollHeight;
}

function setConnection(connected: boolean, detail?: string) {
  $('status-title').textContent = connected ? 'Rameur connecté' : 'En attente du rameur';
  $('status-detail').textContent = detail ?? (connected ? rower.device?.name ?? 'Liaison FTMS active' : 'Bluetooth non connecté');
  $('status-dot').classList.toggle('on', connected);
  connectButton.innerHTML = connected ? 'Déconnecter <span aria-hidden="true">×</span>' : 'Connecter le rameur <span aria-hidden="true">↗</span>';
  updateControls();
}

function updateControls() {
  const enabled = consent.checked && rower.connected && !rower.manualResistance;
  minus.disabled = !enabled;
  plus.disabled = !enabled;
  input.disabled = !enabled;
  $('manual-banner').toggleAttribute('hidden', !rower.manualResistance);
}

function pace(value?: number) {
  if (value == null) return '—:—';
  const seconds = value / 2;
  return `${Math.floor(seconds / 60)}:${Math.floor(seconds % 60).toString().padStart(2, '0')}`;
}

function renderData(data: RowerData) {
  $('watts').textContent = data.instantaneousPower == null ? '—' : String(data.instantaneousPower);
  $('spm').textContent = data.strokeRate == null ? '—' : String(data.strokeRate);
  $('pace').textContent = pace(data.instantaneousPace);
  $('distance').textContent = data.totalDistance == null ? '—' : data.totalDistance.toLocaleString('fr-FR');
  $('strokes').textContent = data.strokeCount == null ? '—' : data.strokeCount.toLocaleString('fr-FR');
  if (data.resistanceLevel != null) {
    $('level-current').textContent = String(data.resistanceLevel);
    input.value = String(data.resistanceLevel);
  }
  $('live-chip').textContent = 'DONNÉES REÇUES';
  $('live-chip').classList.add('active');
}

connectButton.addEventListener('click', async () => {
  connectButton.disabled = true;
  try {
    if (rower.connected) {
      await rower.disconnect();
      setConnection(false);
    } else {
      $('status-detail').textContent = 'Sélectionnez votre rameur dans la fenêtre Bluetooth…';
      await rower.connect();
      setConnection(true, rower.device?.name ?? 'Liaison FTMS active');
    }
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    $('status-detail').textContent = message;
    addLog('INFO', '', `Connexion impossible : ${message}`);
  } finally {
    connectButton.disabled = !bluetoothAvailable;
  }
});

consent.addEventListener('change', () => {
  rower.enableControl(consent.checked);
  updateControls();
});

async function setLevel(level: number) {
  const range = rower.range;
  const clamped = range ? Math.max(range.minimum, Math.min(range.maximum, level)) : level;
  input.value = String(clamped);
  try {
    await rower.setResistance(clamped);
    $('level-current').textContent = String(clamped);
  } catch (error) {
    const message = error instanceof Error ? error.message : String(error);
    $('status-detail').textContent = message;
    addLog('INFO', '', message);
    updateControls();
  }
}

minus.addEventListener('click', () => void setLevel(Number(input.value) - (rower.range?.increment || 1)));
plus.addEventListener('click', () => void setLevel(Number(input.value) + (rower.range?.increment || 1)));
$('clear-log').addEventListener('click', () => { logBox.innerHTML = '<span class="log-placeholder">Journal effacé.</span>'; });
updateControls();
