# Entraînement Indoor

Application native SwiftUI iPhone/iPad (iOS 16), interface française, séances locales et connexion BLE de lecture FTMS.

## Générer le projet Xcode

Installer XcodeGen, puis lancer `xcodegen generate` depuis ce dossier et ouvrir `EntrainementIndoor.xcodeproj` dans Xcode. Le manifeste configure iOS 16, iPhone et iPad, la permission Bluetooth et le mode de fond bluetooth-central.

## Fonctionnalités incluses

- Bibliothèque de cinq entraînements par sport, séances sauvegardées en JSON et historique local.
- Créateur de blocs/groupes, répétitions, minutage mm:ss, prévisualisation et confirmation à partir de trois HIIT dans les sept derniers jours.
- Minuteur fondé sur l'horloge, reprise d'activité, alertes sonores/haptiques, export JSON partageable.
- Décodage FTMS du rameur (2AD1) et lecture plages/caractéristiques; aucune commande n'est envoyée à la machine.

La communication FTMS et les données d'appareils réels doivent être testées avec les modèles ciblés sur un appareil iOS physique.
