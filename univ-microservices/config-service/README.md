# config-service

Serveur de **configuration centralisée** (Spring Cloud Config Server).

| | |
|---|---|
| Port | 8888 |
| Package | `com.ecommerce.config` |
| Technologie | Spring Cloud Config Server, backend `native` |
| Base de données | aucune |

## Fonctionnement
- Annoté `@EnableConfigServer`, profil Spring `native`.
- Lit les fichiers du dossier `configurations/` (`application.properties` commun + `<service>.properties`).
- S'enregistre dans Eureka.
- Exemple : `http://localhost:8888/catalogue-service/default`.

## Variables d'environnement
| Variable | Valeur |
|---|---|
| `SPRING_PROFILES_ACTIVE` | `native` |
| `SPRING_CLOUD_CONFIG_SERVER_NATIVE_SEARCH_LOCATIONS` | `file:/app/configurations/` (Docker) ou `file:/config-repo/` (Kubernetes) |

## Build et exécution
```bash
./mvnw clean package -pl config-service -am -DskipTests
docker build -f config-service/Dockerfile -t config-service:1.0 .
docker run -d --name config-service -p 8888:8888 \
  -e SPRING_PROFILES_ACTIVE=native \
  -e SPRING_CLOUD_CONFIG_SERVER_NATIVE_SEARCH_LOCATIONS=file:/app/configurations/ \
  -v "$(pwd)/configurations:/app/configurations:ro" config-service:1.0
```

## Kubernetes
`k8s/21-config-service-*.yaml`. Le dépôt de configuration est fourni par la ConfigMap `config-repo`, montée dans `/config-repo`.