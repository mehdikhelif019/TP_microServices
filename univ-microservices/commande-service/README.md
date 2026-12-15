# commande-service

Gestion des **commandes** et de leurs lignes.

| | |
|---|---|
| Port | 8082 |
| Package | `com.ecommerce.commande` |
| Base de données | PostgreSQL `commande_db` (conteneur `commande-db`) |
| Dépendances | Eureka, `catalogue-service` (OpenFeign), PostgreSQL |

## Architecture
`controller` → `service` → `repository` → `domain` ; `dto` (+ mapper) ; `client` (OpenFeign) ; gestion globale des erreurs.

## API (via la Gateway : `http://localhost:9000`)
| Méthode | Chemin | Description |
|---|---|---|
| GET | `/api/v1/commandes` | Liste des commandes |
| GET | `/api/v1/commandes/{id}` | Détail d'une commande |
| POST | `/api/v1/commandes` | Création |
| PATCH | `/api/v1/commandes/{id}/statut` | Changement de statut |
| DELETE | `/api/v1/commandes/{id}` | Suppression |

Exemple de corps (`POST`) :
```json
{"lignes":[{"produitId":1,"quantite":2}]}
```

## Communication interservices
À la création d'une commande, le service appelle `catalogue-service` (`GET /api/v1/produits/{id}`) par son nom logique via OpenFeign, et conserve le nom et le prix du produit dans la ligne de commande. Si le catalogue est indisponible, la création échoue. Les lectures (`GET`) restent possibles car elles n'utilisent que la base propre au service.

Ce service est appelé par `paiement-service`.

## Variables d'environnement (profil `docker`)
`SPRING_PROFILES_ACTIVE=docker`, `DB_USER`, `DB_PASSWORD`.
Santé : `/actuator/health`.

## Build et exécution
```bash
./mvnw clean package -pl commande-service -am -DskipTests
docker build -f commande-service/Dockerfile -t commande-service:1.0 .
```

## Kubernetes
`k8s/31-commande-service-*.yaml` ; base : `k8s/11-commande-db-*.yaml` (PVC `commande-db-pvc`).