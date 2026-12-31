# DOP Platform - Pipeline DevSecOps v2

> Document historique (avant orchestration). La version actuelle et les consignes de déploiement sont dans [ci-cd.md](ci-cd.md).

## 1. Diagnostic honnête de l'existant

**Ce qui est déjà solide** (à ne pas minimiser en soutenance) : 9 étapes alignées sur le schéma OWASP
(gitleaks, SCA Dependency-Check + Trivy, SonarCloud, IaC Trivy + actionlint, scan d'images, ZAP, infra scanning,
Conftest/OPA, smoke test), actions et binaires épinglés avec checksum, `permissions: contents: read`,
`concurrency`, audit immuable à chaîne de hachage, MFA TOTP chiffré, rate limiting Redis, conteneurs non-root.

**Ce qui est faible (et ce que le prof peut relever) :**

| # | Constat (fichier) | Gravité | Correction apportée |
|---|---|---|---|
| 1 | **Le DAST ne peut jamais échouer** : `dast.yml` utilise `-I` (ignore les warnings) et `.zap/rules.tsv` n'a aucune règle `FAIL`. ZAP est passif et non authentifié. | Haute | `rules.tsv` avec 11 règles `FAIL` + `SecureHeaders` sur la gateway |
| 2 | **Aucun CD** : pas de publication d'images, pas de déploiement (`docs/ci-cd.md` le dit lui-même). Le sujet du prof cite explicitement les outils de CD. | Haute | `release-supply-chain.yml` + `cd-staging.yml` |
| 3 | **Aucune intégrité de la supply chain** : pas de SBOM, pas de signature, pas de provenance. | Haute | Cosign keyless + SBOM CycloneDX + attestation SLSA, vérifiés avant déploiement |
| 4 | **Pas de SIEM / détection / observabilité** : les logs sont en texte, aucun événement de sécurité structuré, aucune alerte. | Haute | Stack Loki + Alloy + Grafana + règles ATT&CK, logs ECS, événements `SECURITY_EVENT` |
| 5 | **Un seul moteur SAST** (SonarCloud) | Moyenne | CodeQL + Semgrep (OWASP Top 10) |
| 6 | **Nginx sans aucun en-tête de sécurité** (`frontend/nginx.conf`) | Moyenne | CSP stricte, X-Frame-Options, nosniff, Referrer/Permissions-Policy, HSTS |
| 7 | **Conteneurs peu durcis** : pas de `read_only`, `cap_drop`, `no-new-privileges`, limites mémoire. | Moyenne | `docker-compose.yml` durci + 4 règles Rego (la v1 échoue à ces règles, la v2 passe) |
| 8 | Dependabot ne couvre qu'**un** Dockerfile sur 12 | Moyenne | `dependabot.yml` complet |
| 9 | Pas de contrôle des dépendances **avant** fusion | Moyenne | `dependency-review.yml` |
| 10 | Aucune mesure objective de la posture du dépôt | Faible | OpenSSF Scorecard |
| 11 | Gitleaks ignore `docs/` et `src/test/` en entier | Faible | À resserrer (voir §6) |
| 12 | `docs/ci-cd.md` dit que le frontend n'est pas dans le compose : c'est faux | Faible | Mettre la doc à jour |

## 2. Pipeline cible

```
Dev ──► pre-commit (gitleaks)
        │
        ▼
  Pull Request ── CI (build+tests+JaCoCo) ── SonarCloud ── CodeQL ── Semgrep
        │          gitleaks ── Dependency-Check ── Trivy fs ── Dependency Review
        │          Trivy config ── actionlint ── Conftest/OPA (+durcissement)
        │          Compose up ► smoke test ► infra check ► ZAP (règles FAIL)
        ▼
  merge main ──► RELEASE : build 1 fois ► push GHCR ► Trivy (digest) ► SBOM
                           ► Cosign sign ► attestation SBOM ► provenance SLSA
        ▼
  CD staging (approbation) ──► cosign verify (refus si non signé) ► déploiement
                               depuis le registre ► smoke test
        ▼
  Run : logs ECS ► Alloy ► Loki ► règles MITRE ► Alertmanager ► Grafana
```

## 3. Ce qui a été ajouté (fichiers)

| Fichier | Rôle |
|---|---|
| `.github/workflows/release-supply-chain.yml` | Build, push GHCR, gate Trivy par digest, SBOM, signature, provenance (matrice de 12 images) |
| `.github/workflows/cd-staging.yml` | Vérifie les signatures, déploie depuis le registre, smoke test. Environnement GitHub `staging` |
| `docker-compose.release.yml` | Surcharge : utilise les images du registre au lieu de `build:` |
| `.github/workflows/codeql.yml` | SAST #2 (Java, TS, Python), requêtes `security-extended` |
| `.github/workflows/sast-semgrep.yml` | SAST #3, règles OWASP Top 10 / Spring, bloquant sur ERROR |
| `.github/workflows/dependency-review.yml` | Bloque les dépendances vulnérables dans la PR |
| `.github/workflows/scorecard.yml` | Note OpenSSF de la posture du dépôt |
| `.github/dependabot.yml` | Tous les Dockerfile + regroupements |
| `.zap/rules.tsv` | DAST réellement bloquant |
| `api-gateway/.../application-docker.yml` | `SecureHeaders` + suppression des en-têtes `Server` |
| `frontend/nginx.conf` | En-têtes de sécurité, cache maîtrisé |
| `docker-compose.yml` | Durci (read_only, tmpfs, cap_drop, no-new-privileges, mem/pids) |
| `infra/policies/compose_hardening.rego` | Policy as Code CIS Docker 5.x |
| `auth-service/.../AuthService.java` | Événements `SECURITY_EVENT` (échec/succès login, inscription), email pseudonymisé (SHA-256 tronqué) |
| `docker-compose.siem.yml` + `infra/siem/**` | SIEM-lite : Loki, Alloy, Alertmanager, Grafana, dashboard, 4 règles de détection |
| `infra/siem/wazuh/dop_rules.xml` | Règles pour un vrai SIEM/XDR Wazuh (optionnel) |
| `scripts/simulate-attacks.sh` | Génère les attaques pour la démo SIEM |

## 4. Couverture des outils cités par le prof

| Outil des slides | Statut | Où |
|---|---|---|
| Git / GitHub, Jira, Markdown (dev continu) | ✔ | GitHub, clés DODP-n, `docs/` |
| GitHub Actions (CI) | ✔ | `.github/workflows/` |
| SonarQube (SAST) | ✔ SonarCloud | `sonar.yml` |
| OWASP ZAP (DAST) | ✔ | `dast.yml` |
| OWASP Dependency-Check (SCA) | ✔ | `security-sca.yml` |
| Trivy (SCA + conteneur) | ✔ | `security-sca.yml`, `iac-scan.yml`, release |
| OPA (policy) | ✔ | `infra/policies`, `compliance.yml` |
| GitLab CI/CD (SAST+DAST) | ≈ équivalent GitHub Actions | |
| Docker (Swarm/Compose) | ✔ Compose | `docker-compose*.yml` |
| Checkmarx / Fortify / Snyk | ✘ commerciaux | CodeQL + Semgrep jouent le même rôle ; Snyk a un palier gratuit si vous voulez l'ajouter |
| Kubernetes, Argo CD / FluxCD, Terraform, Ansible | ✘ non fait | voir §7 |
| Sysdig / Falco (runtime) | ✘ | partiellement couvert par `read_only` + `cap_drop` ; Falco possible en extension |
| Kubewarden / Kyverno | ✘ | vérification de signature faite avec `cosign verify` dans le CD |
| SIEM | ✔ SIEM-lite + Wazuh optionnel | `infra/siem` |

Formulation honnête pour la soutenance : « CD par GitHub Actions avec images signées et vérifiées ; Kubernetes/Argo CD
est identifié comme étape suivante ». Mieux vaut cela qu'annoncer des outils non utilisés.

## 5. Mise en place (dans cet ordre)

1. **Copier le contenu du pack à la racine du dépôt** (les chemins sont identiques ; écrase `nginx.conf`, `rules.tsv`, `docker-compose.yml`, `dependabot.yml`, `application-docker.yml`, `AuthService.java`, `.env.example`).
2. `docker compose up -d --build --wait` puis `./scripts/smoke-test.sh http://localhost:8080` : **vérifiez que le compose durci démarre** (voir §6, risque n°1).
3. GitHub > Settings > Environments > créer `staging`, cocher *Required reviewers* (vous-mêmes).
4. Settings > Actions > General > *Workflow permissions* : lecture/écriture pour GITHUB_TOKEN (nécessaire pour publier dans GHCR), ou laisser les `permissions:` des jobs faire le travail.
5. Settings > Branches : ajouter aux checks requis `CodeQL`, `Semgrep`, `review` (dependency-review).
6. CodeQL/Scorecard : gratuits sur dépôt **public** ; sur dépôt privé il faut GitHub Advanced Security, sinon désactivez ces deux workflows.
7. Pousser sur `main` : `release-supply-chain` puis `cd-staging` se déclenchent (approuver le déploiement).
8. SIEM : `docker compose -f docker-compose.yml -f docker-compose.siem.yml up -d --build`, Grafana sur http://localhost:3001.

## 6. Ce qu'il faut savoir (limites et risques)

- **Je n'ai pas pu exécuter la stack ni GitHub Actions ici.** Validé : syntaxe de tous les workflows avec actionlint, YAML/JSON, et les politiques Conftest (le compose original échoue aux nouvelles règles, le nouveau passe : 8/8). **Non validé** : le démarrage réel des conteneurs et le comportement des actions sur votre dépôt. Testez tout avant la soutenance.
- **Risque n°1 : `read_only: true`.** Les services Spring Boot ont besoin de `/tmp` (tmpfs fourni). Si un service refuse de démarrer, ajoutez-lui un tmpfs ou retirez `read_only` pour lui, sans retirer la règle Rego : justifiez l'exception.
- **Risque n°2 : règles ZAP `FAIL`.** Si une règle échoue sur une réponse JSON de la gateway, passez-la en `WARN` plutôt que de la retirer, et documentez pourquoi.
- **Risque n°3 : GHCR.** Les paquets créés sont privés ; `cd-staging` se connecte avec `GITHUB_TOKEN` (`packages: read`). Si le dépôt est dans une organisation, vérifiez que le dépôt a accès aux paquets.
- **Le « SIEM » fourni est un SIEM-lite** (collecte, corrélation par règles, alertes, tableaux de bord), pas un SIEM complet. Dites-le : c'est plus crédible. Pour un vrai SIEM/XDR, utilisez Wazuh (`infra/siem/wazuh`, non testé).
- **Alloy monte le socket Docker** : acceptable en démo, à signaler comme point d'attention (en production : agent de noeud).
- **Le DAST reste non authentifié** et limité à la surface de la gateway. Suite logique : exposer l'OpenAPI (springdoc) et lancer `zap-api-scan` avec un JWT.
- **L'application elle-même** : `workflow`, `reconciliation`, `notification`, `reporting`, `document` ne contiennent que la classe principale et un test de démarrage ; `scoring-service` n'a que `/health`. Le contrôle « au moins un test par module » (`compliance.yml`) est donc très permissif. Ne présentez pas ces services comme fonctionnels.
- **JWT partagé** : les services valident le jeton avec le même `JWT_SECRET` (HS256). Piste : clés asymétriques (RS256/EdDSA) avec JWKS, pour qu'un service compromis ne puisse pas forger de jetons.
- **Base H2 en mémoire** (`ddl-auto: create-drop`) : aucune persistance ; à migrer vers PostgreSQL (le S59 cité dans l'ADR).
- **Pas de TLS** entre services ni devant la gateway : HSTS n'a d'effet qu'en HTTPS.
- Gitleaks : resserrer l'allowlist (`docs/.*\.md`, `src/test/`) sur des fichiers précis, sinon un secret dans ces dossiers passe.
- Les versions (Trivy 0.71.0, Loki 3.4.2, Grafana 11.6.0, Alloy 1.8.1, Semgrep 1.119.0, actions `@v3/v4/v5`) sont mes meilleures valeurs ; vérifiez leur existence et laissez Dependabot les maintenir.

## 7. Pour aller plus loin (si le temps le permet)

1. **Kubernetes** : manifestes Kustomize, `kube-linter`/`kubescape` en CI, déploiement sur `kind` dans le runner, **Kyverno** qui refuse les images non signées Cosign, Argo CD pour le GitOps.
2. **ZAP API scan authentifié** avec OpenAPI.
3. **Threat model STRIDE** par service (un tableau dans `docs/`).
4. **Métriques DORA** (fréquence de déploiement, lead time) lues depuis l'API GitHub.
5. **Politique de rétention des logs** et alerte sur la rupture de la chaîne d'audit (`GET /audit/events/verify` appelé périodiquement).

## 8. Alignement Scrum

- **Definition of Done sécurité** : PR approuvée, tous les checks requis verts, aucune alerte CodeQL/Semgrep de sévérité ERROR, couverture sur nouveau code OK, pas de nouveau secret.
- **Stories de sécurité dans le backlog** (clés DODP-n) : abuse cases (« en tant qu'attaquant je veux brute-forcer le login ») liés aux alertes SIEM.
- **Un sprint = un incrément sécurité démontrable** : Sprint N secrets + SCA, N+1 SAST + IaC, N+2 DAST + conformité, N+3 supply chain + CD, N+4 SIEM.
- **Rétrospective** : examiner les faux positifs et les suppressions datées (`dependency-check-suppressions.xml`).
- **Revue de sprint** : démonstration par un échec volontaire (voir §9).

## 9. Scénario de démonstration (7 minutes)

1. **Secret** : commiter une fausse clé AWS sur une branche → gitleaks rouge, PR bloquée.
2. **Dépendance** : ajouter une version vulnérable connue de `jackson-databind` dans une PR → Dependency Review rouge.
3. **Policy** : retirer `USER` d'un Dockerfile ou `cap_drop` du compose → Conftest rouge avec la référence NF/CIS.
4. **Supply chain** : montrer l'onglet *Attestations* du paquet GHCR, puis `cosign verify` en direct ; tenter `cosign verify` sur une image non signée → refus.
5. **CD** : l'approbation d'environnement, puis le smoke test vert.
6. **SIEM** : lancer `scripts/simulate-attacks.sh`, ouvrir Grafana > *DOP Security* et l'alerte `BruteForceLogin` (mapping MITRE T1110).
7. **Score** : afficher le badge/score OpenSSF Scorecard.
