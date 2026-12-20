<p align="center">
  <img src="https://raw.githubusercontent.com/carbure-org/Carbure/main/portal/icon.png" alt="Carbure" width="96">
</p>

<h1 align="center">Carbure Release</h1>

<p align="center">
  <a href="README.md">English</a> · <strong>Français</strong>
</p>

<p align="center">
  <strong>Tous les composants de Carbure, testés ensemble avant chaque release.</strong><br>
  Compile le serveur, le relais push, les apps mobiles et la documentation, lance leurs tests<br>
  de bout en bout contre un vrai serveur dans Docker, et ne publie une release que si tout passe.
</p>

<p align="center">
  <strong>🐳 Docker seulement · 🔗 Serveur, relais, apps, docs · 🚦 Pas de release tant qu'une suite échoue</strong>
</p>

<p align="center">
  <a href="https://carbure.org/"><strong>▶ Découvrir Carbure</strong></a>
</p>

<p align="center">
  <a href="https://github.com/carbure-org/Carbure-release/actions/workflows/e2e.yml"><img src="https://github.com/carbure-org/Carbure-release/actions/workflows/e2e.yml/badge.svg?branch=main" alt="Tests de bout en bout"></a>
  <a href="https://github.com/carbure-org/Carbure-release/actions/workflows/lint.yml"><img src="https://github.com/carbure-org/Carbure-release/actions/workflows/lint.yml/badge.svg?branch=main" alt="Lint"></a>
  <a href="https://github.com/carbure-org/Carbure/releases/latest"><img src="https://img.shields.io/github/v/release/carbure-org/Carbure?label=carbure" alt="Dernière release de Carbure"></a>
  <a href="#démarrer"><img src="https://img.shields.io/badge/platform-macOS_%7C_Linux-lightgrey" alt="Plateforme : macOS, Linux"></a>
  <a href="#démarrer"><img src="https://img.shields.io/badge/stack-Bash_%7C_Docker_Compose_%7C_Playwright-2496ED?logo=docker&logoColor=white" alt="Stack : Bash, Docker Compose, Playwright"></a>
  <a href="https://carbure.org/developpement/"><img src="https://img.shields.io/badge/docs-carbure.org-EF4860" alt="Documentation"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="Licence : MIT"></a>
</p>

## Fonctionnalités

- 🧪 **Une seule commande** lance les tests de bout en bout de tous les composants : `./run.sh`.
- 🐳 **Docker seulement** : le serveur, sa base, le relais push et Playwright tournent dans des conteneurs, rien d'autre à installer que Docker (et un JDK / Xcode pour les apps mobiles).
- 🔁 **Aucun test en double** : chaque dépôt garde ses propres tests de bout en bout ; celui-ci compile les composants et lance ces tests contre le même serveur.
- 🏷️ **N'importe quelle version** : les clones locaux tels quels, ou une branche, un tag ou un commit (`--ref Carbure=v1.14.0`), pour vérifier que les apps marchent encore avec le dernier serveur publié.
- 🚦 **Release verrouillée** : le workflow Release teste les commits de `main`, attend l'approbation d'un mainteneur, puis les tague ; les workflows de release des composants publient.
- 📋 **Un seul rapport** : un résumé par exécution, avec les journaux, le rapport Playwright et les APK.

## Composants

| Suite | Dépôt | Compilation | Tests de bout en bout |
|---|---|---|---|
| `server` | [Carbure](https://github.com/carbure-org/Carbure) | Image Docker `carbure:dev` (`docker/Dockerfile`) | Les tests du portail (`tests/e2e`, Playwright) dans Docker |
| `push` | Carbure-push (privé) | Image Docker `carbure-push:dev` | Le relais démarre avec MariaDB et Redis, `/v1/health` répond, sa base est lue |
| `android` | Carbure-app-android (privé) | `assembleDebug` (play et foss) | `e2e/run.sh` de l'app : compatibilité avec le serveur |
| `ios` | Carbure-app-ios (privé) | Xcode (macOS seulement) | `e2e/run.sh` de l'app, dans le simulateur |
| `docs` | [Carbure-docs](https://github.com/carbure-org/Carbure-docs) | `mkdocs build --strict` | Toutes les pages et tous les liens se construisent |
| `scamprint` | [Carbure-scamprint](https://github.com/carbure-org/Carbure-scamprint) | — | `bsl-fr.yaml` est lu par le lecteur YAML du serveur |

Les suites mobiles démarrent le serveur avec le script de l'app, sur l'image construite par
la suite `server` : toutes les suites d'une exécution testent le même serveur.

## Démarrer

Cloner ce dépôt à côté des autres dépôts Carbure (les clones locaux sont pris tels quels ;
un dépôt absent est cloné depuis GitHub) :

```
~/Workspace/carbure/
├── Carbure/
├── Carbure-app-android/
├── Carbure-app-ios/
├── Carbure-push/
└── Carbure-release/   ← ce dépôt
```

```bash
./run.sh                                # toutes les suites
./run.sh --only server,android          # quelques suites (--list les affiche)
./run.sh --ref Carbure=v1.14.0          # une branche, un tag ou un commit d'un dépôt (répétable)
./run.sh --clone                        # la branche main de chaque dépôt, pas les clones locaux
./run.sh --build                        # reconstruire d'abord les images Docker
./run.sh --keep                         # laisser tourner les piles (portail : http://127.0.0.1:8093/portal/)
```

Prérequis : Docker (Docker Desktop sur macOS) et, pour les suites mobiles, un JDK avec le
SDK Android (Android Studio) et Xcode. La première exécution construit l'image du serveur
(woob : quelques minutes).

Le rapport d'une exécution est dans `reports/<date>/` (`reports/latest/`) : `summary.md`, le
journal de chaque suite, le rapport Playwright (`portal/html`), les APK et les rapports de
tests des apps.

| Variable | Usage |
|---|---|
| `PORTAL_ARGS` | Arguments de `playwright test`, par exemple `specs/auth.spec.js` ou `--shard=1/4` |
| `CARBURE_IMAGE` | Une autre image du serveur (par exemple `ltoinel/carbure:latest`, celle publiée) |
| `WORKSPACE` | Dossier des clones (par défaut : le parent de ce dépôt) |
| `CARBURE_TESTS_TOKEN` | Jeton pour cloner les dépôts privés (CI) |
| `DOCKER_RUN_ARGS`, `PORTAL_COMPOSE_OVERRIDE` | Options supplémentaires des conteneurs (un proxy et son certificat) |

## Release

Le workflow **Release** (Actions › Release › Run workflow) prend la version du serveur
(`1.15.0`) et, en option, l'app Android :

1. il lance toutes les suites sur les commits de `main`, résolus une fois, pour que le
   commit tagué soit celui testé ;
2. il attend l'approbation d'un relecteur de l'environnement `release` ;
3. il pose le tag `vX.Y.Z` sur le commit testé de Carbure, dont le workflow de release
   publie l'image Docker et la release GitHub, et attend qu'il réussisse ;
4. il lance la mise à jour du paquet YunoHost (une pull request sur carbure_ynh) ;
5. si demandé, il pose le tag `v<versionName>` sur le commit testé de l'app Android, dont
   le workflow de release construit l'App Bundle (Google Play) et l'APK (F-Droid).

L'app iOS n'a pas de CI : lancer `./run.sh --only ios` sur un Mac, puis la publier depuis Xcode.

Configuration du dépôt : un secret `CARBURE_RELEASE_TOKEN` (app GitHub ou jeton fin : Contents
en lecture sur tous les dépôts, Contents en écriture sur Carbure et Carbure-app-android,
Actions en écriture sur carbure_ynh ; un tag posé avec le `GITHUB_TOKEN` par défaut ne lance
aucun workflow), et un environnement `release` avec des relecteurs obligatoires.

## Développement

```
run.sh            point d'entrée : options, suites l'une après l'autre, résumé
repos.conf        dépôts et refs par défaut
lib/common.sh     clones (local, branche, tag, commit), images du serveur
suites/<nom>.sh   une suite : compilation, puis tests de bout en bout
stack/*.yml       piles Docker Compose des suites
.github/workflows e2e.yml (chaque nuit, pull requests), release.yml, lint.yml
```

Une nouvelle suite est un `suites/<nom>.sh` (code 0 : réussie, 2 : ignorée sur cette
machine, autre : échouée) déclaré dans `run.sh`. Lint : `shellcheck -x run.sh lib/*.sh suites/*.sh`.

## Assistance

<p>
  <a href="https://discord.gg/QsxYw4Rx9D"><img src="https://img.shields.io/badge/Discord-Rejoindre%20le%20serveur-5865F2?style=for-the-badge&logo=discord&logoColor=white" alt="Rejoindre le serveur Discord de Carbure"></a>
  <a href="https://www.youtube.com/@carbure-org"><img src="https://img.shields.io/badge/YouTube-Voir%20les%20vid%C3%A9os-FF0000?style=for-the-badge&logo=youtube&logoColor=white" alt="Voir les vidéos de Carbure sur YouTube"></a>
</p>

Questions et aide sur [Discord](https://discord.gg/QsxYw4Rx9D). Une suite qui échoue sans
bug d'un composant ? [Ouvrir une issue](https://github.com/carbure-org/Carbure-release/issues).

## Contribuer

Les contributions sont les bienvenues, par une pull request ou une issue. Un test d'un
composant va dans le dépôt de ce composant ; ce dépôt ne fait que les compiler, les
démarrer et les relier. Voir [AGENTS.md](AGENTS.md) pour les conventions communes à tous
les dépôts Carbure.

## Licence

[MIT](LICENSE) © Carbure.
