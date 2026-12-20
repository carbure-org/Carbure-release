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
- 🏷️ **N'importe quelle version** : la branche `main` de chaque dépôt par défaut, une branche, un tag ou un commit (`--ref Carbure=v1.14.0`), ou les clones locaux tels quels (`--local`).
- 🚦 **Release verrouillée** : le workflow Release teste les commits de `main`, attend l'approbation d'un mainteneur, puis les tague ; les workflows de release des composants publient.
- 📋 **Un rapport de release** : un fichier Markdown par exécution, en anglais, avec les commits testés, ce que chaque suite a vérifié et le verdict : prêt pour la release ou non.
- 🧹 **Rien ne traîne** : conteneurs, volumes, clones, journaux et images construites sont supprimés à la fin, même après Ctrl+C.

## Composants

Une exécution est un pipeline, toujours dans cet ordre :

1. **`image`** : l'image du serveur (son `docker/Dockerfile`, celui de la production) est
   construite depuis le commit testé, sous le nom `carbure-release/server:test` (toujours,
   jamais une image restée d'une exécution précédente ; le `carbure:dev` de la pile de
   développement n'est pas touché) ;
2. **`portal`** : les tests de bout en bout du portail tournent sur cette image ;
3. **`android`**, **`ios`** : les tests de bout en bout des apps tournent contre ce même serveur ;
   **`android-release`** : les tests Android tournent aussi contre la dernière release du
   serveur (son tag `vX.Y.Z` le plus haut, la version des utilisateurs), construite depuis ce tag ;
4. puis les autres composants : `scamprint`, `push`, `docs`.

Une étape qui échoue arrête les étapes qui en dépendent, notées *not run* : aucun test du
portail ni des apps sans image, aucun test des apps quand le portail échoue (`--keep-going`
les lance quand même).

| Suite | Dépôt | Compilation | Tests de bout en bout |
|---|---|---|---|
| `image` | [Carbure](https://github.com/carbure-org/Carbure) | Image Docker `carbure-release/server:test` (`docker/Dockerfile`) | — |
| `portal` | [Carbure](https://github.com/carbure-org/Carbure) | — (l'image de `image`) | Les tests du portail (`tests/e2e`, Playwright) dans Docker |
| `android` | Carbure-app-android (privé) | `assembleDebug` (play et foss) | `e2e/run.sh` de l'app : compatibilité avec le serveur |
| `android-release` | Carbure-app-android, Carbure à sa dernière release | Image Docker `carbure-release/server:release` depuis le tag (`SERVER_RELEASE=vX.Y.Z` : une autre) | `e2e/run.sh` de l'app contre le serveur des utilisateurs |
| `ios` | Carbure-app-ios (privé) | Xcode (macOS seulement) | `e2e/run.sh` de l'app, dans le simulateur : compatibilité avec le serveur et tests d'interface |
| `scamprint` | [Carbure-scamprint](https://github.com/carbure-org/Carbure-scamprint) | — | `bsl-fr.yaml` est lu par le lecteur YAML du serveur |
| `push` | Carbure-push (privé) | Image Docker `carbure-release/push:test` | Le relais démarre avec MariaDB et Redis, `/v1/health` répond, sa base est lue |
| `docs` | [Carbure-docs](https://github.com/carbure-org/Carbure-docs) | `mkdocs build --strict` | Toutes les pages et tous les liens se construisent |

Les suites mobiles démarrent le serveur avec le script de l'app, sur l'image construite par
la suite `image` : toutes les suites d'une exécution testent le même serveur.

## Démarrer

Cloner ce dépôt n'importe où : par défaut, une exécution teste la branche `main` de chaque
dépôt, récupérée depuis GitHub dans `.work/`. Avec `--local`, elle teste à la place les
clones posés à côté, tels quels :

```
~/Workspace/carbure/
├── Carbure/
├── Carbure-app-android/
├── Carbure-app-ios/
├── Carbure-push/
└── Carbure-release/   ← ce dépôt
```

```bash
./run.sh                                # toutes les suites sur main : image, portail, apps, puis les autres
./run.sh --only image,portal,android    # quelques suites, toujours dans l'ordre du pipeline (--list)
./run.sh --server v1.14.0 --android latest --ios ma-branche
                                        # la version de chaque composant : un tag, une branche, un
                                        # commit ou latest (tag vX.Y.Z le plus haut) ; main par défaut.
                                        # Options --server --push --android --ios --docs --scamprint
./run.sh --ref Carbure=v1.14.0          # la même chose, par nom de dépôt (répétable)
./run.sh --server-release v1.13.0       # la release serveur de android-release (latest par défaut)
./run.sh --local                        # les clones locaux, modifications non commitées comprises
./run.sh --keep-going                   # tester les apps même quand le portail échoue
./run.sh --keep                         # garder piles, images et .work/ (portail : http://127.0.0.1:8093/portal/)
./run.sh --clean                        # supprimer ce qu'une exécution interrompue ou --keep a laissé
```

Sur GitHub, **Actions › End-to-end tests › Run workflow** propose les mêmes choix, un champ
par composant (serveur, app Android, relais, documentation, ScamPrint, release serveur de
`android-release`) ; iOS ne tourne que sur un Mac. Le rapport et ses preuves sont joints à
l'exécution.

Prérequis : Docker (Docker Desktop sur macOS) et, pour les suites mobiles, un JDK avec le
SDK Android (Android Studio) et Xcode. Chaque exécution commence par construire l'image du
serveur (la première fois avec woob : quelques minutes, ensuite le cache Docker).

### Rapport de release

Chaque exécution, même en échec ou interrompue (Ctrl+C), laisse un dossier
`reports/<date>_<heure>/` (`reports/latest/` pointe vers le dernier ; les 10 derniers sont
gardés, `REPORTS_KEPT`), avec ce qu'il faut pour comprendre ce qui s'est passé :

```
reports/2026-12-20_14-50-38/
├── release-report.md        le rapport, en anglais, aussi affiché à la fin
├── components.tsv           dépôts et commits testés
├── logs/<suite>.log         journal complet de chaque suite
├── portal/html/             rapport Playwright (npx playwright show-report portal/html)
├── portal/results/          captures, traces et contexte d'erreur des tests en échec ou instables
├── portal/api.log, db.log   journaux du serveur et de sa base pendant les tests
├── android/tests-html/      rapport de tests de l'app Android, tests-junit/ ses résultats JUnit
├── android-release/         la même chose, contre la dernière release du serveur
├── ios/*.xcresult           résultats de l'app iOS (à ouvrir dans Xcode)
└── push/stack.log           journaux du relais, de sa base et de Redis
```

`release-report.md` donne :

- **Verdict** : ✅ **READY** (toutes les suites passent sur les commits de `main`, rien
  d'omis), ⚠️ **READY WITH GAPS** (rien n'échoue, mais l'exécution n'a pas tout couvert :
  une suite ignorée comme iOS hors macOS, `--only`, `--local`, `PORTAL_ARGS`,
  `CARBURE_IMAGE`) ou ❌ **NOT READY** (une suite a échoué ou n'a pas pu tourner). Code de
  sortie 1 seulement si pas prêt.
- **Suites** : ce que chacune vérifie, son résultat et ses compteurs (tests Playwright, APK
  construits, tests de compatibilité des apps, pages de la doc…), avec le nom des tests du
  portail en échec ou instables. Une suite de tests où aucun test n'a tourné est en échec.
- **Evidence** : les liens vers les fichiers ci-dessus.
- **Composants** : dépôt, source (ref GitHub ou clone local), commit et version.
- **Échecs** : les dernières lignes du journal de chaque suite en échec.

### Nettoyage

À la fin d'une exécution, même en échec ou interrompue (Ctrl+C), tout le reste de ce
qu'elle a créé est supprimé : les conteneurs et volumes des tests, `.work/` (clones), le
build Xcode du clone iOS et les images qu'elle a construites
(`carbure-release/server:test`, `carbure-release/server:release`,
`carbure-release/push:test`). Les images téléchargées
(MariaDB, Redis, Playwright, Python) sont gardées en cache, comme le cache de build de
Docker. `--keep` garde tout pour déboguer ; `./run.sh --clean` le supprime ensuite. Avec
`--local`, les builds des apps écrivent dans leurs propres clones (`app/build/`, `build/`,
ignorés par Git), comme un build depuis Android Studio ou Xcode.

| Variable | Usage |
|---|---|
| `PORTAL_ARGS` | Arguments de `playwright test`, par exemple `specs/auth.spec.js` ou `--shard=1/4` |
| `CARBURE_IMAGE` | Une autre image du serveur (par exemple `ltoinel/carbure:latest`, celle publiée) : la suite `image` est alors ignorée |
| `REPORTS_KEPT` | Nombre de dossiers de rapport gardés dans `reports/` (10) |
| `WORKSPACE` | Dossier des clones locaux pour `--local` (par défaut : le parent de ce dépôt) |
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

## Feuille de route

Vers un pipeline de release industriel, une issue par étape :

1. [Tests de mise à jour](https://github.com/carbure-org/Carbure-release/issues/2) : version précédente installée, mise à jour vers la nouvelle, données vérifiées (migrations SQL, YunoHost).
2. [Candidat figé](https://github.com/carbure-org/Carbure-release/issues/3) : un commit tagué `rc` testé, puis exactement ses artefacts publiés.
3. [Chaîne d'approvisionnement](https://github.com/carbure-org/Carbure-release/issues/4) : SBOM, signature et provenance de l'image, de l'APK et du relais ; Trivy et scan de secrets sur tous les composants.
4. [Déploiement progressif et retour arrière](https://github.com/carbure-org/Carbure-release/issues/5) : canal bêta (TestFlight, test interne Play, Docker `beta`), promotion, rollback documenté.
5. [Tests non fonctionnels](https://github.com/carbure-org/Carbure-release/issues/6) : performance de base, apps contre l'ancien serveur et inversement.
6. [iOS en CI](https://github.com/carbure-org/Carbure-release/issues/7) : la suite iOS ne tourne aujourd'hui que sur un Mac.

## Développement

```
run.sh            point d'entrée : options, les suites en pipeline, résumé
repos.conf        dépôts et refs par défaut
lib/common.sh     clones (GitHub, branche, tag, commit, local), images construites par le run
lib/android.sh    environnement de build et tests de compatibilité serveur de l'app Android
lib/report.sh     rapport de release et verdict
suites/<nom>.sh   une suite : compilation, puis tests de bout en bout
stack/*.yml       piles Docker Compose des suites
.github/workflows e2e.yml (à la demande, release), release.yml, lint.yml (pull requests)
```

Une nouvelle suite est un `suites/<nom>.sh` (code 0 : réussie, 2 : ignorée sur cette
machine, autre : échouée) déclaré dans `run.sh`, dans `ALL_SUITES` (sa place dans le pipeline) et
dans `needs` (les étapes dont elle dépend). Lint : `shellcheck -x run.sh lib/*.sh suites/*.sh`.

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
