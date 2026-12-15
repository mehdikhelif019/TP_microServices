# catalogue-service

Gestion du **catalogue de produits**.

| | |
|---|---|
| Port | 8081 |
| Package | `com.ecommerce.catalogue` |
| Base de données | PostgreSQL `catalogue_db` (conteneur `catalogue-db`) |
| Dépendances | Eureka, Config Server (optionnel), PostgreSQL |

## Architecture
`controller` → `service` → `repository` → `domain` ; `dto` (+ mapper) ; gestion globale des erreurs (`@RestControllerAdvice`).

## API (via la Gateway : `http://localhost:9000`)
| Méthode | Chemin | Description |
|---|---|---|
| GET | `/api/v1/produits` | Liste des produits |
| GET | `/api/v1/produits/{id}` | Détail d'un produit |
| POST | `/api/v1/produits` | Création |
| PUT | `/api/v1/produits/{id}` | Modification |
| DELETE | `/api/v1/produits/{id}` | Suppression |

Exemple de corps (`POST`) :
```json
{"nom":"Clavier mécanique","description":"Clavier AZERTY rétroéclairé","prix":79.90,"quantiteStock":25}
```

Ce service est appelé par `commande-service` (OpenFeign : `GET /api/v1/produits/{id}`).

## Variables d'environnement (profil `docker`)
`SPRING_PROFILES_ACTIVE=docker`, `DB_USER`, `DB_PASSWORD`.
Santé : `/actuator/health`.

## Build et exécution
```bash
./mvnw clean package -pl catalogue-service -am -DskipTests
docker build -f catalogue-service/Dockerfile -t catalogue-service:1.0 .
```
Lancement complet : `docker compose up -d` (TD1) ou `kubectl apply -f k8s/` (TD2).

## Kubernetes
`k8s/30-catalogue-service-*.yaml` ; base : `k8s/10-catalogue-db-*.yaml` (PVC `catalogue-db-pvc`).