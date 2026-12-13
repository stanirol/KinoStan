# KinoStan

Sources de l’application iOS KinoStan, assemblées depuis la révision existante du projet. Le code Swift a été conservé tel quel.

## Créer le projet dans Xcode

1. Dans Xcode, créez un projet **iOS > App**, nommé **KinoStan**, avec l’interface **SwiftUI** et une cible iOS **16.0** ou ultérieure.
2. Ajoutez tous les fichiers `.swift` du dossier `Sources` à la cible KinoStan (et retirez le fichier `App` généré par Xcode si cela crée une deuxième entrée `@main`).
3. Ajoutez `Info.plist` aux réglages de la cible en tant que fichier d’informations, ou reportez ses valeurs dans les réglages/Info de la cible. Vérifiez le nom d’affichage et l’identifiant de bundle dans les réglages de signature.
4. Activez **Signing & Capabilities > Background Modes > Uses Bluetooth LE accessories** (Bluetooth central).
5. Gardez la description d’utilisation Bluetooth `NSBluetoothAlwaysUsageDescription` de l’Info.plist.
6. Ajoutez `KS_jaune_noir_2_apercu.png` aux ressources du projet et configurez-le comme icône via un jeu d’images **AppIcon** dans `Assets.xcassets` (générez les tailles requises par Xcode si nécessaire).

Le projet doit être testé sur un appareil iOS physique pour valider la communication Bluetooth.
