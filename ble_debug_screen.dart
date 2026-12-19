import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';
import '../../ble/ble_log.dart';
import '../../ble/ble_manager.dart';
import '../../ble/domyos_bike_adapter.dart';
import '../../ble/fitness_device.dart';
import '../../ble/ftms_rower_adapter.dart';

class BleDebugScreen extends StatefulWidget {
  const BleDebugScreen({super.key});
  @override State<BleDebugScreen> createState() => _BleDebugScreenState();
}
class _BleDebugScreenState extends State<BleDebugScreen> {
  final BleManager manager = BleManager.instance;
  final BleLog log = BleLog.instance;
  final TextEditingController _raw = TextEditingController();
  final TextEditingController _template = TextEditingController();
  final TextEditingController _indices = TextEditingController();
  final TextEditingController _initFrames = TextEditingController();
  final TextEditingController _keepAlive = TextEditingController();
  final ScrollController _logScroll = ScrollController();
  bool _checksum = false;
  @override void initState() { super.initState(); manager.initialize(); manager.addListener(_refresh); log.addListener(_refresh); }
  void _refresh() {
    if (!mounted) return;
    if (manager.fitnessDevice is DomyosBikeAdapter) _populateBike(manager.fitnessDevice! as DomyosBikeAdapter);
    setState(() {});
  }
  void _populateBike(DomyosBikeAdapter adapter) {
    if (_template.text.isEmpty) _template.text = adapter.config.resistanceTemplate;
    if (_indices.text.isEmpty) _indices.text = adapter.config.rxIndices.entries.map((e) => '${e.key}:${e.value}').join(', ');
    if (_initFrames.text.isEmpty) _initFrames.text = adapter.config.initFrames.join('
');
    if (_keepAlive.text.isEmpty) _keepAlive.text = adapter.config.keepAliveFrame;
  }
  @override void dispose() {
    manager.removeListener(_refresh); log.removeListener(_refresh);
    _raw.dispose(); _template.dispose(); _indices.dispose(); _initFrames.dispose(); _keepAlive.dispose();
    _logScroll.dispose(); super.dispose();
  }
  String _name(ScanResult r) => r.device.platformName.isEmpty ? 'Appareil ${r.device.remoteId.str}' : r.device.platformName;
  Future<void> _scan() async { await manager.scanAll(); }
  Future<void> _sendRaw() async {
    try {
      final bytes = BleLog.fromHex(_raw.text);
      if (bytes.isEmpty) return;
      if (!manager.connected) { log.error('Émission ignorée : aucun appareil connecté.'); return; }
      if (manager.fitnessDevice is DomyosBikeAdapter) {
        await (manager.fitnessDevice! as DomyosBikeAdapter).sendHex(_raw.text, includeChecksum: _checksum);
      } else if (manager.fitnessDevice is FtmsRowerAdapter) {
        log.error('Hex brut désactivé sur FTMS afin de préserver le verrouillage explicite du contrôle.');
        return;
      } else if (manager.device != null) {
        final services = await manager.device!.discoverServices();
        BluetoothCharacteristic? characteristic;
        for (final service in services) {
          for (final candidate in service.characteristics) {
            if (candidate.properties.write || candidate.properties.writeWithoutResponse) {
              characteristic = candidate;
              break;
            }
          }
          if (characteristic != null) break;
        }
        if (characteristic == null) { log.error('Aucune caractéristique inscriptible trouvée.'); return; }
        final frame = _checksum ? DomyosBikeAdapter.withChecksum(bytes) : bytes;
        log.tx('Envoi hex brut (première caractéristique inscriptible)', frame);
        await characteristic.write(frame, withoutResponse: characteristic.properties.writeWithoutResponse && !characteristic.properties.write);
      }
    } catch (e) { log.error('Hex invalide ou envoi impossible : $e'); }
  }
  Future<void> _saveBike() async {
    final a = manager.fitnessDevice;
    if (a is! DomyosBikeAdapter) return;
    try {
      final indices = <String, int>{};
      for (final item in _indices.text.split(',')) {
        if (item.trim().isEmpty) continue;
        final parts = item.split(':');
        if (parts.length != 2) throw const FormatException('Indices attendus : speed:2, cadence:3…');
        indices[parts[0].trim()] = int.parse(parts[1].trim());
      }
      a.config..resistanceTemplate = _template.text.trim()
        ..rxIndices = indices
        ..initFrames = _initFrames.text.split('
').map((e) => e.trim()).where((e) => e.isNotEmpty).toList()
        ..keepAliveFrame = _keepAlive.text.trim();
      await a.saveConfig();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Configuration enregistrée')));
    } catch (e) { log.error('Configuration invalide : $e'); }
  }
  Future<void> _copyLog() async {
    await Clipboard.setData(ClipboardData(text: log.entries.map((e) => e.formatted).join('
')));
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Journal copié')));
  }
  String _controlLabel(ControlState state) => switch (state) {
    ControlState.unavailable => 'Indisponible', ControlState.notRequested => 'Non autorisé',
    ControlState.requesting => 'Autorisation…', ControlState.granted => 'Contrôle autorisé',
    ControlState.lost => 'Contrôle perdu', ControlState.manualOnly => 'Mode manuel après refus',
  };
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Domyos Trainer'), actions: [
      IconButton(tooltip: 'Balayer', onPressed: manager.scanning ? null : _scan, icon: const Icon(Icons.bluetooth_searching)),
      if (manager.connected) IconButton(tooltip: 'Déconnecter', onPressed: manager.disconnect, icon: const Icon(Icons.link_off)),
    ]),
    body: SafeArea(child: ListView(padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
      _introCard(), const SizedBox(height: 12),
      _sectionHeader('Appareils BLE', trailing: manager.scanning ? const SizedBox(width: 18,height:18,child:CircularProgressIndicator(strokeWidth:2)) : null),
      if (!manager.scanning && manager.scanResults.isEmpty) const _EmptyHint('Aucun appareil trouvé. Lancez un balayage puis réveillez le matériel.'),
      ...manager.scanResults.map(_deviceTile),
      if (manager.lastError != null) Padding(padding: const EdgeInsets.only(top:8), child: Text(manager.lastError!,style: const TextStyle(color: Colors.orangeAccent))),
      if (manager.connected && manager.fitnessDevice != null) ...[
        const SizedBox(height: 18), _sectionHeader('Mesures en direct'), _metricsCard(manager.fitnessDevice!),
        const SizedBox(height: 12), _controlCard(manager.fitnessDevice!),
        if (manager.fitnessDevice is DomyosBikeAdapter) ...[const SizedBox(height: 12), _bikeConfigCard()],
        const SizedBox(height: 12), _rawCard(),
      ],
      const SizedBox(height: 18), _logCard(),
    ])),
  );
  Widget _introCard() => Card(child: Padding(padding: const EdgeInsets.all(18), child: Row(children: [
    Container(width:48,height:48,decoration:BoxDecoration(color: Theme.of(context).colorScheme.primary.withOpacity(.12),borderRadius:BorderRadius.circular(14)),child:Icon(Icons.sensors,color:Theme.of(context).colorScheme.primary)),
    const SizedBox(width:14), const Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('Atelier BLE',style:TextStyle(fontSize:18,fontWeight:FontWeight.w700)),SizedBox(height:4),Text('Diagnostic et contrôle expérimental • étape 1',style:TextStyle(color:Colors.white60,fontSize:12))])),
  ])));
  Widget _sectionHeader(String title,{Widget? trailing}) => Padding(padding:const EdgeInsets.fromLTRB(2,8,2,8),child:Row(children:[Expanded(child:Text(title,style:const TextStyle(fontSize:17,fontWeight:FontWeight.w700))),if(trailing!=null)trailing]));
  Widget _deviceTile(ScanResult result) {
    final favorite = manager.favoriteIds.contains(result.device.remoteId.str);
    final isConnected = manager.device?.remoteId == result.device.remoteId && manager.connected;
    final advertised = result.advertisementData.serviceUuids.map((e)=>e.toString()).join(' • ');
    return Card(child: ListTile(
      leading: Icon(isConnected ? Icons.bluetooth_connected : Icons.bluetooth,color:isConnected?Colors.lightGreenAccent:null),
      title: Text(_name(result),maxLines:1,overflow:TextOverflow.ellipsis),
      subtitle: Text('${result.device.remoteId.str}  •  ${result.rssi} dBm${advertised.isEmpty?'':'
$advertised'}',maxLines:2,overflow:TextOverflow.ellipsis),
      isThreeLine: advertised.isNotEmpty,
      trailing: Row(mainAxisSize:MainAxisSize.min,children:[IconButton(tooltip:favorite?'Retirer des favoris':'Ajouter aux favoris',onPressed:()=>manager.toggleFavorite(result.device.remoteId.str),icon:Icon(favorite?Icons.star:Icons.star_border,color:favorite?Colors.amber:null)),IconButton(tooltip:'Connecter',onPressed:manager.connecting?null:()=>manager.connect(result.device),icon:const Icon(Icons.link))]),
    ));
  }
  Widget _metricsCard(FitnessDevice adapter) {
    final d=adapter.data;
    final metrics = <(String, String)>[
      if(d.speedKmh!=null)('Vitesse','${d.speedKmh!.toStringAsFixed(1)} km/h'),
      if(d.cadenceRpm!=null)('Cadence','${d.cadenceRpm} tr/min'),
      if(d.strokeRate!=null)('Cadence rameur','${d.strokeRate!.toStringAsFixed(1)} coups/min'),
      if(d.averageStrokeRate!=null)('Cadence moyenne','${d.averageStrokeRate!.toStringAsFixed(1)} coups/min'),
      if(d.strokeCount!=null)('Coups', '${d.strokeCount}'),
      if(d.distanceMeters!=null)('Distance','${d.distanceMeters} m'),
      if(d.paceSecondsPer500m!=null)('Allure','${d.paceSecondsPer500m} s / 500 m'),
      if(d.powerWatts!=null)('Puissance','${d.powerWatts} W'),
      if(d.resistanceLevel!=null)('Résistance','${d.resistanceLevel}'),
      if(d.energyKcal!=null)('Énergie','${d.energyKcal} kcal'),
      if(d.heartRate!=null)('Fréquence cardiaque','${d.heartRate} bpm'),
      if(d.met!=null)('MET','${d.met}'),
      if(d.elapsedSeconds!=null)('Temps écoulé','${d.elapsedSeconds} s'),
      if(d.remainingSeconds!=null)('Temps restant','${d.remainingSeconds} s'),
    ];
    return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(adapter.protocolName,style:const TextStyle(color:Colors.white60,fontSize:12)),const SizedBox(height:10),
      if(metrics.isEmpty)const Text('En attente des notifications de mesure…',style:TextStyle(color:Colors.white54))
      else Wrap(spacing:10,runSpacing:10,children:metrics.map((m)=>_metric(m.$1,m.$2)).toList()),
    ])));
  }
  Widget _metric(String label,String value)=>Container(padding:const EdgeInsets.symmetric(horizontal:12,vertical:10),decoration:BoxDecoration(color:const Color(0xFF25282D),borderRadius:BorderRadius.circular(12)),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(label,style:const TextStyle(fontSize:11,color:Colors.white54)),const SizedBox(height:3),Text(value,style:const TextStyle(fontWeight:FontWeight.w700))]));
  Widget _controlCard(FitnessDevice adapter) {
    if(adapter is FtmsRowerAdapter) return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      const Text('Contrôle FTMS',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16)),const SizedBox(height:6),Text('État : ${_controlLabel(adapter.controlState)}${adapter.resistanceRange==null?'':' • plage ${adapter.resistanceRange!.minimum}–${adapter.resistanceRange!.maximum}'}',style:const TextStyle(color:Colors.white60)),
      const SizedBox(height:12),Wrap(spacing:8,runSpacing:8,children:[
        FilledButton.icon(onPressed:adapter.controlState==ControlState.granted||adapter.controlState==ControlState.manualOnly||!manager.connected?null:manager.authorizeControl,icon:const Icon(Icons.verified_user),label:const Text('Autoriser le contrôle')),
        OutlinedButton(onPressed:adapter.controlState==ControlState.granted?()=>manager.setResistance((adapter.data.resistanceLevel??adapter.resistanceRange?.minimum??0)-1):null,child:const Text('− Résistance')),
        OutlinedButton(onPressed:adapter.controlState==ControlState.granted?()=>manager.setResistance((adapter.data.resistanceLevel??adapter.resistanceRange?.minimum??0)+1):null,child:const Text('+ Résistance')),
      ]),if(adapter.controlState==ControlState.manualOnly)const Padding(padding:EdgeInsets.only(top:8),child:Text('Cinq refus consécutifs : commandes désactivées, utilisation manuelle uniquement.',style:TextStyle(color:Colors.orangeAccent,fontSize:12))),
    ])));
    if(adapter is DomyosBikeAdapter) return Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Commande vélo UART',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16)),const SizedBox(height:8),const Text('Protocole non vérifié. Utilisez uniquement après confirmation du matériel.',style:TextStyle(color:Colors.orangeAccent,fontSize:12)),const SizedBox(height:8),Wrap(spacing:8,children:[OutlinedButton(onPressed:()=>manager.setResistance(((adapter.data.resistanceLevel??0)-1).clamp(0,32)),child:const Text('−')),OutlinedButton(onPressed:()=>manager.setResistance((adapter.data.resistanceLevel??0)+1),child:const Text('+'))])])));
    return const SizedBox.shrink();
  }
  Widget _bikeConfigCard()=>Card(child:ExpansionTile(title:const Text('Configuration vélo • À VÉRIFIER'),subtitle:const Text('Trames et indices non validés sur matériel réel',style:TextStyle(color:Colors.orangeAccent,fontSize:11)),childrenPadding:const EdgeInsets.fromLTRB(16,0,16,16),children:[
    _field(_template,'Gabarit résistance (hex, {R} = octet niveau)'),const SizedBox(height:8),
    _field(_indices,'Indices RX clé:index (ex. speed:2, cadence:3)',maxLines:2),const SizedBox(height:8),
    _field(_initFrames,'Trames init. (une séquence hex par ligne)',maxLines:2),const SizedBox(height:8),
    _field(_keepAlive,'Trame keep-alive (hex)'),const SizedBox(height:10),
    Align(alignment:Alignment.centerRight,child:FilledButton.icon(onPressed:_saveBike,icon:const Icon(Icons.save),label:const Text('Enregistrer'))),
  ]));
  Widget _field(TextEditingController controller,String label,{int maxLines=1})=>TextField(controller:controller,maxLines:maxLines,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder(),isDense:true));
  Widget _rawCard()=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Envoi hex brut',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16)),const SizedBox(height:8),
    TextField(controller:_raw,decoration:const InputDecoration(labelText:'Octets hex (ex. F0 AD 05)',border:OutlineInputBorder(),isDense:true),),
    SwitchListTile(contentPadding:EdgeInsets.zero,title:const Text('Ajouter checksum (somme modulo 256)'),value:_checksum,onChanged:(v)=>setState(()=>_checksum=v)),
    Align(alignment:Alignment.centerRight,child:FilledButton.icon(onPressed:manager.connected?_sendRaw:null,icon:const Icon(Icons.send),label:const Text('Envoyer'))),
  ])));
  Widget _logCard()=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[const Expanded(child:Text('Journal BLE TX / RX',style:TextStyle(fontWeight:FontWeight.w700,fontSize:16))),IconButton(tooltip:log.paused?'Reprendre':'Pause',onPressed:()=>setState(()=>log.paused=!log.paused),icon:Icon(log.paused?Icons.play_arrow:Icons.pause)),IconButton(tooltip:'Copier',onPressed:_copyLog,icon:const Icon(Icons.copy)),IconButton(tooltip:'Effacer',onPressed:log.clear,icon:const Icon(Icons.delete_outline))]),
    Text('${log.entries.length} événements${log.paused?' • en pause':''}',style:const TextStyle(color:Colors.white54,fontSize:11)),const SizedBox(height:8),
    Container(height:260,padding:const EdgeInsets.all(10),decoration:BoxDecoration(color:const Color(0xFF0A0B0D),borderRadius:BorderRadius.circular(12)),child:log.entries.isEmpty?const Center(child:Text('Le journal apparaîtra ici.',style:TextStyle(color:Colors.white38))):ListView.builder(controller:_logScroll,itemCount:log.entries.length,itemBuilder:(context,index){final e=log.entries[index];final color=switch(e.direction){BleLogDirection.tx=>Colors.lightBlueAccent,BleLogDirection.rx=>Colors.lightGreenAccent,BleLogDirection.error=>Colors.orangeAccent,BleLogDirection.info=>Colors.white60};return Padding(padding:const EdgeInsets.only(bottom:5),child:SelectableText(e.formatted,style:TextStyle(fontFamily:'monospace',fontSize:10,color:color)));})),
  ])));
}
class _EmptyHint extends StatelessWidget { const _EmptyHint(this.text); final String text; @override Widget build(BuildContext context)=>Card(child:Padding(padding:const EdgeInsets.all(16),child:Text(text,style:const TextStyle(color:Colors.white54)))); }
