# paiement-service

Gestion des **paiements** associés aux commandes.

| | |
|---|---|
| Port | 8083 |
| Package | `com.ecommerce.paiement` |
| Base de données | PostgreSQL `paiement_db` (conteneur `paiement-db`) |
| Dépendances | Eureka, `commande-service` (OpenFeign), PostgreSQL |

## Architecture
`controller` → `service` → `repository` → `domain` ; `dto` (+ mapper) ; `client` (OpenFeign) ; gestion globale des erreurs.

## API (via la Gateway : `http://localhost:9000`)
| Méthode | Chemin | Description |
|---|---|---|
| GET | `/api/v1/paiements` | Liste des paiements |
| GET | `/api/v1/paiements/{id}` | Détail d'un paiement |
| GET | `/api/v1/paiements/commande/{commandeId}` | Paiements d'une commande |
| POST | `/api/v1/paiements` | Création |
| DELETE | `/api/v1/paiements/{id}` | Suppression |

Modes de paiement : `CARTE_BANCAIRE`, `VIREMENT`, `PAYPAL`, `ESPECES`.
Statuts : `EN_ATTENTE`, `ACCEPTE`, `REFUSE`, `REMBOURSE`.

Exemple de corps (`POST`) :
```json
{"commandeId":1,"modePaiement":"CARTE_BANCAIRE"}
```

## Communication interservices
À la création d'un paiement, le service appelle `commande-service` (`GET /api/v1/commandes/{id}`) par son nom logique via OpenFeign afin de vérifier la commande et d'en récupérer le montant. Le paiement ne stocke que `commandeId` (pas de clé étrangère vers une autre base).

## Variables d'environnement (profil `docker`)
`SPRING_PROFILES_ACTIVE=docker`, `DB_USER`, `DB_PASSWORD`.
Santé : `/actuator/health`.

## Build et exécution
```bash
./mvnw clean package -pl paiement-service -am -DskipTests
docker build -f paiement-service/Dockerfile -t paiement-service:1.0 .
```

## Kubernetes
`k8s/32-paiement-service-*.yaml` ; base : `k8s/12-paiement-db-*.yaml` (PVC `paiement-db-pvc`).