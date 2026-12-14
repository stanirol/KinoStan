# KinoStan Web

Console d’entraînement web pour rameur compatible **FTMS** : connexion Bluetooth Low Energy, affichage des données en direct et contrôle facultatif de la résistance. L’application fonctionne localement dans le navigateur; elle n’envoie aucune donnée vers un serveur.

## Installation et démarrage

Prérequis : Node.js et npm. À la racine du projet :

```sh
npm install
npm run dev
```

Ouvrir l’adresse locale indiquée par Vite (habituellement `http://localhost:5173`). Pour publier sur un domaine, le site doit être servi en HTTPS.

## Navigateurs

Web Bluetooth est pris en charge ici avec **Chrome ou Microsoft Edge**. **Safari et iOS ne sont pas pris en charge**, notamment parce que Safari sur iOS ne fournit pas l’API Web Bluetooth requise. Le navigateur doit autoriser l’accès Bluetooth.

## Utilisation

1. Mettre le rameur sous tension, puis ouvrir l’application dans Chrome ou Edge.
2. Cliquer sur **Connecter le rameur** et sélectionner l’appareil dans la fenêtre Bluetooth.
3. Les données disponibles (cadence, puissance, allure, distance et coups) s’affichent à la réception des notifications FTMS; les trames sont consultables dans le journal.
4. Le contrôle de résistance est désactivé par défaut. Cocher **Autoriser le contrôle de la résistance** pour activer les boutons +/−, puis n’effectuer que de petits changements en vérifiant le rameur. Certaines machines ou versions de micrologiciel peuvent refuser les commandes. Après cinq refus consécutifs, le contrôle est signalé comme manuel et les commandes s’arrêtent.
5. Utiliser **Déconnecter** pour terminer la session.

La commande de résistance est toujours protégée par une autorisation explicite de l’utilisateur et n’est envoyée que lorsque le rameur est connecté. Le fonctionnement et l’échelle de résistance peuvent dépendre du modèle et du micrologiciel; vérifier la machine réelle avant tout usage.

## Compilation

```sh
npm run build
npm run preview
```

## Publier avec Git

Créer un dépôt GitHub, puis remplacer `VOTRE-UTILISATEUR` et `VOTRE-DEPOT` par vos valeurs :

```sh
git init
git add .
git commit -m "Initialise KinoStan Web"
git branch -M main
git remote add origin https://github.com/VOTRE-UTILISATEUR/VOTRE-DEPOT.git
git push -u origin main
```

Pour publier une mise à jour :

```sh
git add .
git commit -m "Décrit la mise à jour"
git push
```

## Publication sur GitHub Pages

Le dépôt inclut un workflow GitHub Actions qui compile l’application et publie le dossier `dist` sur GitHub Pages à chaque `push` sur `main` (ou manuellement depuis l’onglet **Actions**). Pour activer la publication :

1. Pousser le projet sur GitHub, sur la branche `main`.
2. Dans le dépôt, ouvrir **Settings > Pages**.
3. Dans **Build and deployment**, choisir **Source: GitHub Actions**.
4. Vérifier l’exécution du workflow **Deploy to GitHub Pages** dans **Actions**. Une fois terminé, ouvrir l’URL Pages indiquée par GitHub.

La compilation utilise des chemins relatifs afin de fonctionner sous le sous-chemin d’un dépôt GitHub Pages. Le site nécessite HTTPS et un navigateur compatible avec Web Bluetooth. Sur iPhone et iPad, tous les navigateurs iOS, Firefox compris, reposent sur WebKit et ne fournissent pas cette API; le bouton de connexion est donc désactivé et un avertissement s’affiche.

## Licence

MIT — voir [`LICENSE`](LICENSE).
