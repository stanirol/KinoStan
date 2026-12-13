# KinoStan

Sources de l’application iOS KinoStan (SwiftUI, iOS 16+). L’application fonctionne localement, sans service serveur ni ressources Kinomap. Le contrôle FTMS reste désactivé tant que la case d’autorisation n’est pas cochée sur l’écran avant départ.

## Créer le projet dans Xcode

1. Créez un projet **iOS > App**, nommé **KinoStan**, avec l’interface **SwiftUI** et une cible iOS **16.0** ou ultérieure.
2. Ajoutez tous les fichiers `.swift` du dossier `Sources` à la cible KinoStan (et retirez le fichier `App` généré par Xcode si cela crée une deuxième entrée `@main`).
3. Utilisez `Info.plist` dans les réglages de la cible ou reportez ses valeurs dans les réglages/Info de la cible; vérifiez l’identifiant de bundle et la signature.
4. Activez **Signing & Capabilities > Background Modes > Uses Bluetooth LE accessories** (Bluetooth central). `Info.plist` déclare `UIBackgroundModes` avec `bluetooth-central`.
5. Conservez la chaîne `NSBluetoothAlwaysUsageDescription` d’`Info.plist` afin que l’utilisateur voie la demande de permission Bluetooth.
6. L’icône iOS est déclarée dans `Assets.xcassets/AppIcon.appiconset/Contents.json` et attend le fichier **`KS_jaune_noir_2.png`**, 1024 × 1024 px. Le fichier `KS_jaune_noir_2.png` (1024 × 1024) est inclus dans le jeu d’icône livré. Les aperçus `*_apercu.png` ne sont pas utilisés comme icône.
7. Le mode audio d’arrière-plan n’est pas activé. Ne déclarez `UIBackgroundModes` → `audio` que si vous ajoutez ultérieurement une fonction audio qui l’exige; le minuteur et les alertes actuels ne nécessitent pas de conserver l’app en audio en arrière-plan.

## Test sur le rameur

Checklist de test réel — **Domyos-ROW-1120** (iPhone physique requis; l’environnement de livraison ne dispose pas de Xcode ni d’un rameur pour vérifier la compatibilité radio) :

- [ ] Dans Xcode, vérifier iOS 16+, identifiant/signature, inclusion des sources Swift, `NSBluetoothAlwaysUsageDescription` et `bluetooth-central` dans `UIBackgroundModes`.
- [ ] Ajouter l’icône 1024 × 1024 au chemin indiqué dans la section précédente; compiler et installer sur un iPhone.
- [ ] Allumer le rameur, activer Bluetooth, puis ouvrir KinoStan. Autoriser l’accès Bluetooth dans la boîte de dialogue iOS (ou Réglages iOS > Confidentialité et sécurité > Bluetooth).
- [ ] Choisir le rameur et démarrer une séance facile; sur l’écran avant départ, laisser **Autoriser le contrôle** décoché pour confirmer qu’aucune commande FTMS n’est envoyée.
- [ ] Revenir à l’écran avant départ, cocher explicitement **Autoriser le contrôle**, puis démarrer. Vérifier le panneau **TEST BLUETOOTH · FTMS** : lecture Feature `2ACC`, plages `2AD6` / `2AD8`, notifications `2AD1`, indications `2AD9` et journal des opérations.
- [ ] Confirmer l’ordre du journal : contrôle demandé (`00`), réponse positive `80 00 01`, démarrage (`07`), réponse positive `80 07 01`, puis résistance (`04 …`). Tester d’abord le niveau facile et utiliser les boutons ± pour les changements d’un cran.
- [ ] Vérifier à l’écran du rameur que le niveau affiché varie comme attendu. Si le rameur refuse les commandes, vérifier l’état « Résistance manuelle » et cesser le test; cinq refus consécutifs bloquent les envois.
- [ ] Contrôler pause/reprise, changement de bloc, arrêt et reconnexion. Pause/arrêt/déconnexion ne doivent pas envoyer de niveau nul ni remettre la résistance à zéro; l’écran indique que le niveau est conservé.
- [ ] Si une vraie fonction audio d’arrière-plan est ajoutée, ajouter alors `audio` à `UIBackgroundModes` et tester séparément la politique audio iOS. Ce projet n’en a pas besoin.

La communication est locale en Bluetooth LE FTMS; aucune cible d’affichage (cadence ou allure) n’est transmise comme commande. La puissance cible en watts n’est utilisée que si la caractéristique Feature l’annonce, qu’une plage puissance existe et que le bloc contient une cible en watts; sinon le code revient au niveau de résistance.
