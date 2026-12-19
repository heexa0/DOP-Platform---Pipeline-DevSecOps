# État d'avancement (consolidation)

Dépôt consolidé = `feature/Dev-JD` (intégration) + `main` (audit immuable). Données issues de l'export Jira.

## Terminé (Done dans Jira)
S1–S15 (fondations, authentification, assujettis, brouillon, biens immobiliers), S40, S41, S50, S51, S52, S60, S79, S82.

## En cours
S17 (revenus), S53 (chiffrement AES) : Zakaria. S55, S64 : jihad.

## À vérifier
- CI : certains checks étaient en échec (9/11 sur Dev-JD). À corriger avant de fusionner quoi que ce soit.
- Branche `feature/DODP-12-github-actions-ci` (14 commits) non incluse ici.
- Le conflit `api-gateway/application-docker.yml` a été résolu : syntaxe Spring Cloud 2025 (`server.webflux`), route audit sans StripPrefix.

## Où trouver quoi
- Pipelines : `.github/workflows/` (ci, sonar, sca, dast, iac-scan, secrets-scan, compliance, frontend)
- Tests : `*/src/test/java/` dans chaque service
- Interface web : `frontend/`
- Lancement local : `docker-compose up` (voir README)
