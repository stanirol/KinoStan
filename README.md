# Domyos Trainer — étape 1

Base Flutter en français pour explorer une connexion BLE avec certains équipements Domyos : architecture, adaptateurs de protocole et écran de diagnostic. Cette étape ne comprend pas encore de séance guidée.

> **Avertissement :** le code BLE n’a pas été testé sur un appareil réel. Le protocole du vélo Domyos UART, ses trames d’initialisation, son keep-alive et les indices de ses mesures sont explicitement **à vérifier**. N’envoyez pas de commandes de contrôle avant d’avoir validé le comportement sur votre matériel.

## Matériel et plateformes

- Android avec Bluetooth Low Energy (minSdk 21).
- iOS 16 ou ultérieur, avec Bluetooth activé.
- Appareil FTMS (service standard `0x1826`, notamment rameur), ou vélo Domyos utilisant le service UART `49535343-FE7D-4AE5-8FA9-9FAFD205E455`.
- Le nom « Domyos » ou le service FTMS aide au repérage ; les appareils inconnus peuvent être visibles dans le balayage général.

## Prérequis et lancement

1. Installer le SDK Flutter stable (Dart 3.3 ou supérieur) et1. Installer le SDK Flutter stable (Dart 3.3 ou supérieur) et un environnement Android/iOS adapté.
2. Depuis la racine du dépôt, exécuter `flutter create --org io.github.stanirol --platforms android,ios .` pour générer la structure native complète, notamment les fichiers Gradle/Xcode et les wrappers manquants. Si la commande remplace les réglages natifs personnalisés, recopier les permissions de `android/app/src/main/AndroidManifest.xml` et les clés de `ios/Runner/Info.plist` fournies ici.
3. Régler la version Android minimale sur **21** et iOS sur **16.0** dans les fichiers de build générés.
4. Exécuter `flutter pub get`, puis `flutter run` sur un appareil physique compatible BLE. Vérifier également `flutter analyze`.

Les permissions de balayage et connexion Bluetooth Android 12+, les permissions Bluetooth historiques plafonnées à l’API 30, `neverForLocation`, `WAKE_LOCK` et la fonctionnalité BLE sont déclarés dans le manifeste fourni. La localisation peut être requise par d’anciens appareils Android. iOS fournit la description d’usage Bluetooth en français et les modes de fond `bluetooth-central` et `audio`.

## Écran de diagnostic

1. Autoriser Bluetooth (et, si le système l’exige, la localisation), toucher l’icône de balayage et réveiller l’appareil.
2. Sélectionner l’équipement par nom/adresse et contrôler le protocole reconnu après connexion.
3. Sur rameur FTMS, contrôler les caractéristiques, les mesures en direct et la plage de résistance. Le contrôle FTMS n’est sollicité qu’après action explicite sur **« Autoriser le contrôle »**. Utiliser ensuite les boutons de résistance. Après cinq refus consécutifs, les commandes sont bloquées et le mode manuel est signalé.
4. Sur vélo UART, examiner et éditer le gabarit `F0 AD {R}`, les indices de réception, les trames init/keep-alive et leur checksum. Les valeurs initiales sont expérimentales et sauvegardées en JSON dans les préférences locales, par identifiant d’appareil.
5. Le champ hex brut accepte des octets séparés ou contigus. Le journal permet pause, copie et effacement ; il consigne les trames TX/RX ainsi que les statuts.

## Architecture (étape 1)

- `lib/ble/ble_manager.dart` : permissions, balayage, favoris, connexion et reconnexion (trois tentatives immédiates puis nouvelle série toutes les 15 secondes pendant une session).
- `lib/ble/fitness_device.dart` : modèle de données commun.
- `lib/ble/ftms_rower_adapter.dart` : décodage de Rower Data FTMS `0x2AD1`, fonctionnalités `0x2ACC`, plage `0x2AD6` et contrôle explicite `0x2AD9`.
- `lib/ble/domyos_bike_adapter.dart` : UART expérimental, configuration JSON et checksum par somme modulo 256.
- `lib/ble/ble_log.dart` : journal singleton TX/RX et utilitaires hexadécimaux.
- `lib/ui/debug/ble_debug_screen.dart` : écran de diagnostic. `workout/`, `player/` et `history/` sont réservés aux prochaines étapes.

## Feuille de route

1. **Étape actuelle — architecture, BLE et écran debug.**
2. Valider et stabiliser les protocoles sur les équipements réels ; fiabiliser les autorisations, reconnexions et contrôles.
3. Construire les séances d’entraînement, la lecture audio et les profils/configurations.
4. Ajouter l’historique, les graphiques, l’export/partage et les tests de bout en bout.

## Statut et limites

Cette archive est le code de l’étape 1, **pas une application certifiée ni un protocole confirmé**. Le SDK Flutter n’était pas disponible dans l’environnement de préparation ; `flutter pub get`, `flutter analyze` et les compilations Android/iOS n’ont donc pas été exécutés. Les noms d’API FlutterBluePlus et les versions de dépendances restent à confirmer avec le SDK Flutter installé. Validation manuelle du code et intégrité de l’archive uniquement.

## Licence

MIT — voir [LICENSE](LICENSE).
