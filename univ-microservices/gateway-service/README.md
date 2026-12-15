# gateway-service

**Point d'entrée unique** de l'application (Spring Cloud Gateway).

| | |
|---|---|
| Port | 9000 |
| Package | `com.ecommerce.gateway` |
| Dépendances | Eureka (résolution des noms logiques), Config Server (optionnel) |
| Base de données | aucune |

## Routes
| Chemin | Destination |
|---|---|
| `/api/v1/produits/**` | `lb://catalogue-service` |
| `/api/v1/commandes/**` | `lb://commande-service` |
| `/api/v1/paiements/**` | `lb://paiement-service` |

`lb://` signifie que la Gateway interroge Eureka pour trouver les instances du service et répartit la charge entre elles ; aucune adresse n'est écrite en dur.

## Variables d'environnement
`SPRING_PROFILES_ACTIVE=docker` (le profil `docker` configure l'URL d'Eureka et du Config Server).
Santé : `/actuator/health`.

## Build et exécution
```bash
./mvnw clean package -pl gateway-service -am -DskipTests
docker build -f gateway-service/Dockerfile -t gateway-service:1.0 .
```

Test : `curl http://localhost:9000/api/v1/produits`

## Kubernetes
`k8s/40-gateway-service-*.yaml` (Service `ClusterIP`) exposé à l'extérieur par l'Ingress `k8s/50-ingress.yaml`.