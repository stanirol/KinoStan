import Foundation
import CoreBluetooth
import Combine
@MainActor final class GestionnaireRameur:NSObject,ObservableObject,CBCentralManagerDelegate,CBPeripheralDelegate {
@Published private(set)var connecte=false;@Published private(set)var metriques=Metriques();@Published private(set)var plageResistance:ClosedRange<Int>?;@Published private(set)var plagePuissance:ClosedRange<Int>?;@Published private(set)var fonctionnalites:Data?;@Published private(set)var dernierStatut:Data?;private var central:CBCentralManager!;private var peripherique:CBPeripheral?;private var caracteres:[CBUUID:CBCharacteristic]=[:];private var reprises=0;private var retry:Timer?
override init(){super.init();central=CBCentralManager(delegate:self,queue:.main)}
func scanner(){guard central.state == .poweredOn else{return};central.scanForPeripherals(withServices:[UUIDFTMS.service])}
func centralManagerDidUpdateState(_ central:CBCentralManager){if central.state == .poweredOn,peripherique==nil{scanner()}}
func centralManager(_ c:CBCentralManager,didDiscover p:CBPeripheral,advertisementData:[String:Any],rssi:NSNumber){guard peripherique==nil else{return};peripherique=p;c.stopScan();p.delegate=self;c.connect(p,options:nil)}
func centralManager(_ c:CBCentralManager,didConnect p:CBPeripheral){connecte=true;reprises=0;retry?.invalidate();retry=nil;p.discoverServices([UUIDFTMS.service])}
func centralManager(_ c:CBCentralManager,didFailToConnect p:CBPeripheral,error:Error?){connecte=false;reconnecter()};func centralManager(_ c:CBCentralManager,didDisconnectPeripheral p:CBPeripheral,error:Error?){connecte=false;reconnecter()}
private func reconnecter(){guard let p=peripherique else{return};if reprises<3{reprises += 1;central.connect(p,options:nil)}else{retry?.invalidate();retry=Timer.scheduledTimer(withTimeInterval:15,repeats:true){[weak self] t in guard let self=self,let p=self.peripherique else{t.invalidate();return};self.central.connect(p,options:nil)}}}
func peripheral(_ p:CBPeripheral,didDiscoverServices error:Error?){for s in p.services ?? []{p.discoverCharacteristics([UUIDFTMS.feature,UUIDFTMS.rameur,UUIDFTMS.controle,UUIDFTMS.statut,UUIDFTMS.plageResistance,UUIDFTMS.plagePuissance],for:s)}}
func peripheral(_ p:CBPeripheral,didDiscoverCharacteristicsFor s:CBService,error:Error?){for c in s.characteristics ?? []{caracteres[c.uuid]=c;if c.uuid==UUIDFTMS.rameur || c.uuid==UUIDFTMS.statut{p.setNotifyValue(true,for:c)};if [UUIDFTMS.feature,UUIDFTMS.plageResistance,UUIDFTMS.plagePuissance].contains(c.uuid){p.readValue(for:c)}}}
func peripheral(_ p:CBPeripheral,didUpdateValueFor c:CBCharacteristic,error:Error?){guard let d=c.value else{return};switch c.uuid{case UUIDFTMS.rameur:if let m=lireRameur(d){metriques=m};case UUIDFTMS.feature:fonctionnalites=d;case UUIDFTMS.statut:dernierStatut=d;case UUIDFTMS.plageResistance:plageResistance=lirePlage(d);case UUIDFTMS.plagePuissance:plagePuissance=lirePlage(d);default:break}}
// Pas d'écriture 2AD6 : l'application observe uniquement le rameur.
}
