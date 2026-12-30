# DOP Platform — Pipeline DevSecOps (version orchestrée)

**Projet académique · CI/CD sécurisé · Shift-left + shift-right**
Point d'entrée : `.github/workflows/pipeline.yml` — **DOP Platform - DevSecOps Pipeline**.

## 1. Ce que garantit la chaîne

Les jobs sont réellement reliés par `needs`. Une release n'est jamais déclenchée indépendamment des vérifications du même commit. Les pull requests ne publient ni images ni signatures. Sur `main`, le pipeline ne déploie que les digests des 12 images publiées, scannées, signées et attestées dans la même exécution.

```mermaid
flowchart TD
  A[Push ou Pull Request] --> B[CI Java 21 + Python 3.12 + React]
  A --> C[SAST Semgrep et CodeQL]
  A --> D[Secrets Gitleaks et SCA Trivy]
  A --> E[IaC Trivy + actionlint + OPA]
  A --> O[SonarCloud et Dependency-Check si configurés]
  B --> F{Shift-left gate}
  C --> F
  D --> F
  E --> F
  O --> F
  F -->|OK| G[Build local + scan image + smoke test]
  F -->|Échec| X[Release bloquée]
  G --> H[DAST ZAP et contrôle runtime]
  G --> I[SIEM test de détection]
  H --> J{Gate intégration}
  I --> J
  J -->|Échec| X
  J -->|PR / develop / schedule| K[Rapports et résultat final]
  J -->|main push ou manuel| L[12 images candidates GHCR]
  L --> M[Scan digest + SBOM + signatures + provenance]
  M --> N{Vérification des 12 digests}
  N -->|OK| P[Staging Docker Compose + smoke test]
  N -->|Échec| X
  P --> Q[DevSecOps gate]
```

## 2. Contrôles et conditions de blocage

| Étape | Outils | Condition de blocage / preuve |
|---|---|---|
| CI | Maven, JUnit, JaCoCo, pytest, Node, TypeScript, Vite | Tests/build en échec ; rapports test et couverture |
| Contrôle du pipeline | unittest, actionlint | Gate CVE, manifeste incomplet/falsifié, YAML/actions non conformes |
| Secrets | Gitleaks (historique complet) | Secret détecté ou outil en erreur ; SARIF masqué |
| SAST | Semgrep (règles publiques OWASP), CodeQL (Java, JS/TS, Python) | Semgrep ERROR ; CodeQL doit s'exécuter, résultats dans Code scanning. Configurer une règle GitHub Code scanning pour bloquer selon les alertes. |
| SCA | Trivy fs, Dependency-Check optionnel, Dependabot, Dependency Review optionnel | Trivy CRITICAL avec correctif disponible ; NVD CVSS ≥ 9 si activé ; Dependency Review HIGH+ si activé et graphe disponible |
| IaC | Trivy config, actionlint | HIGH/CRITICAL ou lint en erreur |
| Policy as Code | OPA/Conftest | Toute règle deny (ports, utilisateur, healthcheck, secrets, durcissement) |
| Container scanning | Trivy image | CRITICAL corrigible ou scan en erreur ; JSON exhaustif, y compris non corrigibles |
| Intégration | Docker Compose, curl | Healthcheck, routage SPA/API, JWT, MFA, 401, 429, exposition réseau, non-root, filesystem immuable |
| DAST | OWASP ZAP baseline | Règle passive FAIL de .zap/rules.tsv ou outil en erreur ; rapport HTML/JSON |
| SIEM-lite | ECS, Alloy, Loki, Alertmanager, Grafana | 8 échecs de connexion de test retrouvés dans Loki et alerte BruteForceLogin active dans Alertmanager |
| Release | Buildx, GHCR, Trivy, CycloneDX, Cosign/OIDC | Scan publié en échec, image non signée, SBOM non attestée ou opération en erreur |
| Provenance | BuildKit, GitHub Artifact Attestations si supporté | Attestation GitHub générée et vérifiée sur dépôt public ou si explicitement activée |
| CD | Compose, Cosign, attestations | Manifeste incomplet, signature/SBOM fausse, mauvais commit, provenance invalide (si activée), health/smoke en échec |
| Posture/monitoring | Scorecard (public, hebdomadaire/manuel), Dependabot | Scorecard donne une mesure de posture ; n'est pas une porte bloquante |

Une CVE CRITICAL sans correctif reste visible dans le JSON et les warnings : ce n'est pas une déclaration d'absence de risque. La politique existante de blocage des CRITICAL corrigibles est préservée ; aucune CVE trouvée n'est automatiquement ignorée par ID. Évaluer les non-corrigibles manuellement en production. Le scan des manifests exclut les POM à cause des timeouts constatés dans l'ancien analyseur Trivy ; les dépendances Java effectivement embarquées sont scannées dans les JAR des images. Activer en plus Dependency-Check pour analyser le graphe Maven hors runtime.

## 3. Déclencheurs

- `feature/**`, `fix/**`, `develop` : validation complète jusqu'à intégration, sans publication.
- PR vers `main`/ `develop` : contrôles de la PR, y compris Dependabot ; aucun secret Sonar/NVD pour PR de fork ou Dependabot.
- Push sur `main` ou lancement manuel sur `main` : validation, release signée puis staging.
- Planification hebdomadaire : rescanner même si le code est inchangé, sans publier ni déployer.
- Scorecard : indépendant, posture du dépôt public.

GitHub Actions → ouvrir le workflow **DOP Platform - DevSecOps Pipeline** → job **DevSecOps gate**. Les artefacts sont disponibles en fin de run sous *Artifacts*. Ils ne sont pas des preuves de succès avant une exécution réelle.

## 4. Paramétrage GitHub

Aucune clé externe obligatoire pour le cœur de la chaîne : GITHUB_TOKEN et OIDC intégrés, scanners communautaires et registres publics. Vérifier que GitHub Actions est autorisé à exécuter les actions employées et à publier les packages GHCR du dépôt. GitHub peut exiger d'associer un package préexistant au dépôt.

Dans **Settings → Secrets and variables → Actions**, renseigner les options uniquement après avoir configuré le service correspondant :

| Type | Nom | Valeur |
|---|---|---|
| Variable | ENABLE_NVD | true après création du secret NVD_API_KEY |
| Secret | NVD_API_KEY | Votre clé NVD (jamais la coller dans un commit ou en clair) |
| Variable | ENABLE_SONAR | true après configuration du projet SonarCloud |
| Secret | SONAR_TOKEN | Jeton d'analyse SonarCloud |
| Variables | SONAR_ORGANIZATION, SONAR_PROJECT_KEY | Identifiants réels du projet sur SonarCloud |
| Variable | ENABLE_CODEQL | Automatique sur dépôt public ; true pour un dépôt privé compatible GitHub Code Security ; false pour désactiver sur public |
| Variable | ENABLE_DEPENDENCY_REVIEW | true seulement après activation du Dependency graph et vérification du support |
| Variable | ENABLE_SCORECARD | Automatique sur dépôt public ; false pour désactiver |
| Variable | ENABLE_GITHUB_ATTESTATIONS | Sur public automatique ; sur privé true uniquement si le plan supporte les attestations |

Le mode par défaut ne rend pas SonarCloud/NVD obligatoires : ils étaient la source d'échecs de configuration sur le dépôt. Lorsqu'activés sur un run autorisé, ils sont bloquants. Pas de faux badge vert : le résumé indique les contrôles sautés.

Dans **Settings → Environments**, créer `staging`, restreindre à la branche `main`. Si disponible, configurer des approbateurs pour démontrer la validation humaine. Dans **Rulesets ou Branch protection** pour `main` et `develop` :

- Exiger une pull request et une approbation.
- Exiger le check **DevSecOps gate** après une première exécution (choisir le libellé exact dans l'interface).
- Remplacer les anciens checks obligatoires, sinon ils bloqueront la fusion parce que les anciens workflows sont désormais réutilisables.
- Activer Dependency graph via Settings → Security / Advanced Security avant ENABLE_DEPENDENCY_REVIEW.
- Ajouter protection Code scanning si vous souhaitez bloquer une fusion sur des résultats CodeQL, car un job d'analyse réussi ne signifie pas zéro vulnérabilité.

## 5. Démo SIEM locale (en environnement propre)

Les commandes génèrent des identifiants jetables, écrasent le fichier .env local : **ne pas exécuter ci-env.sh dans une instance comportant de vraies données**.

```bash
# À la racine du dépôt, sur une machine Docker disponible.
bash scripts/ci-env.sh
docker compose -f docker-compose.yml -f docker-compose.siem.yml up -d --build --wait
bash scripts/smoke-test.sh
bash scripts/siem-test.sh
# Grafana : http://localhost:3001 ; admin / valeur GRAFANA_ADMIN_PASSWORD du .env local
# Dashboard DOP Security : événements de sécurité, erreurs et activité authentification.
docker compose -f docker-compose.yml -f docker-compose.siem.yml down -v
```

Le test SIEM envoie 8 échecs de connexion volontaires exclusivement à 127.0.0.1, dans la stack de test. Il vérifie la corrélation d'une empreinte de sujet dans Loki, puis l'alerte active dans Alertmanager. Les preuves sont dans `reports/siem/` et l'artefact integration-security-evidence. Les emails ne sont pas journalisés en clair.

## 6. Diagnostic des échecs du dépôt (base 2b64978, 28 décembre 2026)

| Observation réelle | Modification |
|---|---|
| [DAST #41](https://github.com/heexa0/DOP-Platform---Pipeline-DevSecOps/actions/runs/52298595660) : exit 126 ; scripts originaux non-exécutables dans le ZIP | droits exécutables et appels explicites bash, timeouts, diagnostic Compose |
| [SCA #41](https://github.com/heexa0/DOP-Platform---Pipeline-DevSecOps/actions/runs/52281921203) : secret NVD_API_KEY absent | NVD activable avec secret ; Trivy obligatoire sans compte |
| Même run : CRITICAL sur les 10 images Java + frontend | rafraîchir les bases, mise à jour des paquets OS dans les Dockerfiles, scan complet conservé. Les logs authentifiés identifient Tomcat 10.1.55 et Netty 4.1.135.Final ; mises à niveau correctives 10.1.62 et 4.1.137.Final. Les CVE Spring MVC 6.2.19 pour lesquelles Trivy ne propose qu’une version majeure 7.x nécessitent une migration compatible distincte. La résolution doit être vérifiée par un nouveau run |
| [Dependency Review #37](https://github.com/heexa0/DOP-Platform---Pipeline-DevSecOps/actions/runs/51889865036) : dependency graph non activé | opt-in explicite, procédure d'activation |
| [Sonar #39](https://github.com/heexa0/DOP-Platform---Pipeline-DevSecOps/actions/runs/51889865003) : exit 1 | projet et token paramétrables ; refus d'exécution sans configuration |
| [Semgrep #39](https://github.com/heexa0/DOP-Platform---Pipeline-DevSecOps/actions/runs/51889864952) : exit 1, détails protégés par login | moteur mis à jour, setuptools épinglé (ancien log : pkg_resources absent), règle OWASP, analyse stricte, rapports préservés. Corriger les véritables findings après lecture du SARIF. |
| Release indépendante des gates, CD par tag, SBOM vérifiée sur un seul service | graphe needs + manifeste de 12 digests provenant du même run ; vérification de toutes les signatures et attestations SBOM |

## 7. Limites et décisions

- Le staging est **réel mais éphémère** sur runner GitHub Actions (pas un serveur de production). Déploiement persistant, TLS, base persistante séparée, sauvegardes et rollback vers un digest validé nécessitent votre infrastructure et sa configuration. Le CD ne reconstruit aucune image.
- Les images d'intégration sont construites localement ; les candidates GHCR sont reconstruites après validation sur main puis re-scannées et re-testées en staging. Cela coûte du temps mais évite la publication d'images depuis une PR non approuvée. La base Java partagée réduit le travail local.
- ZAP est un scan **passif et non authentifié**. Les tests JWT/MFA/rate limiting sont des smoke tests indépendants. Un DAST actif authentifié/OpenAPI est une extension distincte ; ne pas le présenter comme exécuté.
- SIEM-lite = journalisation centralisée, corrélation et alertes. Wazuh n'est pas déployé ; il n'existe que des règles de démonstration. Stack SIEM de démo : Docker socket monté par Alloy (même read-only, accès puissant) et exceptions root explicites. Ne pas utiliser cette configuration en production sans isolation et durcissement. La porte de scan d'images couvre les 12 images applicatives + Redis, pas les quatre images tierces de monitoring.
- Le registre public de règles Semgrep et les tags d'actions majeurs/images de base ne sont pas immuables. Épingler les actions par SHA vérifié et les bases par digest, verrouiller les dépendances Python et établir une procédure de mise à jour vérifiée avant exploitation réelle.
- Les réglages du repository et les logs détaillés n'ont pas pu être consultés/modifiés sans autorisation GitHub. Validation locale : syntaxe YAML et Bash, intégrité patch et 12 tests unitaires des gates. Maven, Docker et actionlint ne sont pas disponibles dans l'environnement de travail ; les jobs complets doivent être lancés sur GitHub.
