# discovery-service

Serveur d'annuaire **Eureka** : les microservices s'y enregistrent et s'y retrouvent par leur nom logique.

| | |
|---|---|
| Port | 8761 |
| Package | `com.ecommerce.eureka` |
| Technologie | Spring Cloud Netflix Eureka Server |
| Base de données | aucune |

## Fonctionnement
- Annoté `@EnableEurekaServer`.
- Ne s'enregistre pas lui-même (`register-with-eureka=false`, `fetch-registry=false`).
- Interface web : `http://localhost:8761`.

## Build et exécution
```bash
# depuis univ-microservices/
./mvnw clean package -pl discovery-service -am -DskipTests
docker build -f discovery-service/Dockerfile -t discovery-service:1.0 .
docker run -d --name discovery-service -p 8761:8761 discovery-service:1.0
```

## Kubernetes
`k8s/20-discovery-service-deployment.yaml` et `k8s/20-discovery-service-service.yaml` (Service `ClusterIP` `discovery-service:8761`).