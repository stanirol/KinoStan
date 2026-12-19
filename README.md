# Domyos Coach — iOS natif (étape 1)

Socle SwiftUI/CoreBluetooth pour iPhone et iPad sous iOS/iPadOS 17. La première étape fournit un onglet Debug BLE et un onglet Réglages. Les caractéristiques non confirmées du protocole vélo sont isolées en mode diagnostic et aucune commande vélo n'est envoyée automatiquement.

## Ouvrir et signer dans Xcode

1. Créez un dépôt GitHub vide, puis décompressez cette archive dans un dossier de travail. Dans ce dossier, initialisez Git (`git init`), ajoutez les fichiers (`git add .`), créez un commit (`git commit -m "Initialisation iOS native"`), ajoutez l'URL du dépôt (`git remote add origin URL_DU_DEPOT`) et poussez la branche (`git push -u origin main`).
2. Installez [XcodeGen](https://github.com/yonaskolb/XcodeGen) si nécessaire. Depuis la racine du projet, exécutez `xcodegen generate`, puis ouvrez `DomyosCoach.xcodeproj` dans Xcode. Le fichier `project.yml` est la source de génération du projet Xcode.
3. Dans Xcode, sélectionnez la cible **DomyosCoach**, puis **Signing & Capabilities**. Choisissez votre **Team**. Remplacez si besoin l'identifiant provisoire `com.example.domyoscoach` par un identifiant unique.
4. Branchez un iPhone ou un iPad, sélectionnez-le comme destination d'exécution, puis utilisez **Run**. Autorisez l'accès Bluetooth au premier lancement. Répétez sur un appareil de chaque format si vous en avez un.

## Essai BLE avec nRF Connect

Sur iPhone/iPad, installez **nRF Connect** et utilisez-le pour repérer le rameur ou le cardiofréquencemètre. Relevez les services/UUID annoncés. Dans Domyos Coach, ouvrez **Debug BLE**, lancez le scan et connectez un périphérique reconnu. L'app recherche les services FTMS `1826`, fréquence cardiaque `180D` et les noms préfixés par `Domyos`. L'écran affiche les mesures décodées lorsqu'elles sont disponibles, ainsi que les octets bruts TX/RX. Les périphériques peuvent refuser plusieurs connexions simultanées : déconnectez nRF Connect avant de tester l'app.

Les commandes de résistance FTMS sont désactivées tant que le contrôle n'a pas été accordé par le point de contrôle. Les commandes manuelles et l'envoi hexadécimal sont des outils de diagnostic à utiliser prudemment. Le cadre vélo propriétaire n'est pas validé et n'est jamais transmis automatiquement.

## Utiliser l'onglet Debug

- **Scanner** recherche les périphériques correspondants; sélectionnez **Connecter** puis **Déconnecter** au besoin.
- **Favori** enregistre l'identifiant du périphérique sur l'appareil; **Reconnexion rapide** tente trois reconnexions rapprochées, puis réessaie toutes les 15 secondes tant que la tentative est active.
- Les mesures en direct et le petit graphique sont alimentés par les notifications reçues. **Demander le contrôle** attend la réponse FTMS avant d'autoriser les réglages.
- Les boutons `−` et `+` envoient un seul incrément de résistance, après contrôle accordé. Le champ hexadécimal transmet les octets saisis via la caractéristique disponible; il est destiné au diagnostic.
- **Journal TX/RX** conserve un tampon limité de trames hexadécimales. Effacez-le depuis le bouton associé.
- Dans **Réglages**, l'option de session maintient l'écran éveillé. Les données de séance SwiftData constituent seulement le modèle local de base à cette étape.

## Limites de cette étape

La présence et le comportement des caractéristiques dépendent du matériel. Les hypothèses de résolution FTMS et la trame propriétaire vélo sont explicitement marquées non confirmées. Les tests matériels et la compilation/signature Xcode doivent être réalisés sur macOS avec Xcode et les appareils ciblés.
