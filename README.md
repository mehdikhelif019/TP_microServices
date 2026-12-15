# Migration d'une application e-commerce vers des microservices — Docker, Docker Compose et Kubernetes (Minikube)

**Module :** Techniques de conteneurisation et microservices — TD n°1 et TD n°2
**Étudiant :** _NOM Prénom_ — _Master …_
**Projet de départ :** <https://github.com/slamalotfi/univ>
**Date de rendu :** 14/12/2026

---

## Sommaire

1. [Contenu du dépôt](#1-contenu-du-dépôt)
2. [Environnement de travail](#2-environnement-de-travail)
3. [TD n°1 — Migration, Docker et Docker Compose](#3-td-n1--migration-docker-et-docker-compose)
4. [TD n°2 — Déploiement Kubernetes avec Minikube](#4-td-n2--déploiement-kubernetes-avec-minikube)
5. [Comparaisons et conclusion](#5-comparaisons-et-conclusion)
6. [Difficultés rencontrées et solutions](#6-difficultés-rencontrées-et-solutions)
7. [Annexe — Réponses théoriques](#7-annexe--réponses-théoriques)

---

## 1. Contenu du dépôt

```text
.
├── README.md                      ← ce compte rendu
├── docs/screenshots/              ← captures d'écran référencées dans ce rapport
├── univ/                          ← projet de départ (monolithe : 1 pom.xml, 6 lanceurs)
└── univ-microservices/            ← architecture cible (6 projets Maven AUTONOMES, sans POM parent commun)
    ├── discovery-service/         ← Eureka Server            (8761)
    ├── config-service/            ← Spring Cloud Config      (8888)
    ├── catalogue-service/         ← API produits             (8081)
    ├── commande-service/          ← API commandes            (8082)
    ├── paiement-service/          ← API paiements            (8083)
    ├── gateway-service/           ← Spring Cloud Gateway     (9000)
    │   └── (chacun : pom.xml autonome, mvnw, Dockerfile, src/)
    ├── configurations/            ← dépôt de configuration du Config Server (backend native)
    ├── docker-compose.yaml        ← TD1 : orchestration locale
    ├── .env                       ← identifiants PostgreSQL de DÉVELOPPEMENT (TD1)
    ├── build-all.ps1              ← construit les 6 images (une par dossier)
    ├── k8s/                       ← TD2 : manifests Kubernetes
    └── tests/                     ← corps JSON utilisés pour tester les API
```

---

## 2. Environnement de travail

| Outil | Version / remarque |
|---|---|
| Système | Windows 11 (TD2 final) — la première réalisation a été faite sous Linux (machine de la fac) |
| JDK | 27 (Temurin) — `java.version=27` dans le `pom.xml` de chaque service |
| Spring Boot / Spring Cloud | 4.1.2 / 2025.1.2 |
| Maven | Maven Wrapper (`mvnw`) fourni |
| Docker Desktop | _version_ |
| Minikube / kubectl | _version_ |

```powershell
java -version
mvn -version
git --version
docker --version
minikube version
kubectl version --client
```

![Versions des outils](docs/screenshots/t1-01-versions-outils.png)

---

# 3. TD n°1 — Migration, Docker et Docker Compose

## 3.1 Récupération du projet (§6)

```powershell
git clone https://github.com/slamalotfi/univ.git
cd univ
```

Éléments identifiés dans le projet initial : le `pom.xml` unique, les six classes de démarrage Spring Boot (`com.ecommerce.launchers.*Application`) et les six profils de configuration (`application-eureka.properties`, `application-config.properties`, `application-gateway.properties`, `application-catalogue.properties`, `application-commande.properties`, `application-paiement.properties`).

## 3.2 Analyse de l'architecture initiale (§7)

### Constat

Le projet de départ est **un seul module Maven** (un `pom.xml`, un seul arbre `src/`) qui contient le code des six applications. Chaque application a sa classe `main` dans `com.ecommerce.launchers` et un profil Spring (`-Dspring-boot.run.profiles=catalogue`, etc.). Les trois services métier partagent **une seule base PostgreSQL** (`ecommerce`).

| Composant | Rôle | Classe de démarrage | Port |
|---|---|---|---|
| Eureka | annuaire de services | `EurekaApplication` | 8761 |
| Config Server | configuration centralisée (`native`) | `ConfigApplication` | 8888 |
| Gateway | point d'entrée unique | `GatewayApplication` | 9000 |
| Catalogue | produits (`/api/v1/produits`) | `CatalogueApplication` | 8081 |
| Commande | commandes (`/api/v1/commandes`) | `CommandeApplication` | 8082 |
| Paiement | paiements (`/api/v1/paiements`) | `PaiementApplication` | 8083 |

Dépendances entre composants : `commande → catalogue` (OpenFeign `CatalogueClient`, lecture d'un produit) et `paiement → commande` (OpenFeign `CommandeClient`, lecture d'une commande).

![Clonage du dépôt et ouverture dans IntelliJ](docs/screenshots/t1-02-clone-et-ouverture-ide.png)

### Limites d'un module Maven partagé

* **Dépendances** : toutes les dépendances de tous les services sont dans un seul POM (serveur Eureka *et* client Eureka, Config Server, Gateway MVC, JPA…). Chaque processus embarque des bibliothèques dont il n'a pas besoin, avec un risque de conflits (ex. Jersey 3 pour Eureka, Gateway, Config Server).
* **Compilation** : modifier une classe du paiement recompile et re-teste tout le projet ; un seul artefact JAR est produit pour six applications.
* **Déploiement indépendant impossible** : on ne peut pas livrer une nouvelle version du catalogue sans livrer l'ensemble. La mise à l'échelle est « tout ou rien ».
* **Couplage des données** : une seule base `ecommerce` → un service peut lire/écrire les tables d'un autre.

### Schéma — architecture initiale

```mermaid
flowchart TB
    subgraph MONO["Module Maven unique (1 pom.xml, 1 JAR, 6 lanceurs)"]
        direction LR
        EU[Eureka :8761]
        CF[Config Server :8888]
        GW[Gateway :9000]
        CA[Catalogue :8081]
        CO[Commande :8082]
        PA[Paiement :8083]
    end
    CLIENT([Client]) --> GW
    GW --> CA & CO & PA
    CO -. Feign .-> CA
    PA -. Feign .-> CO
    CA & CO & PA --> DB[(PostgreSQL unique « ecommerce »)]
```

### Schéma — architecture microservices cible

```mermaid
flowchart TB
    CLIENT([Client]) --> GW[gateway-service :9000]
    subgraph INFRA[Infrastructure]
        EU[discovery-service :8761]
        CF[config-service :8888]
    end
    subgraph METIER[Services métier - 1 POM, 1 image, 1 base chacun]
        CA[catalogue-service :8081] --- DBC[(catalogue_db)]
        CO[commande-service :8082] --- DBO[(commande_db)]
        PA[paiement-service :8083] --- DBP[(paiement_db)]
    end
    GW -->|lb://| CA & CO & PA
    CO -. OpenFeign .-> CA
    PA -. OpenFeign .-> CO
    GW & CA & CO & PA -. enregistrement .-> EU
    GW & CA & CO & PA -. configuration .-> CF
```

### Tableau comparatif

| Critère | Monolithe / module partagé | Microservices (cible) |
|---|---|---|
| Couplage | Fort : code, dépendances, base communs | Faible : contrats REST, une base par service |
| Maintenance | Un changement touche tout le build | Chaque service évolue et se teste isolément |
| Scalabilité | Tout ou rien | Par service (ex. 2 réplicas du catalogue seulement) |
| Déploiement | Un seul artefact | Une image Docker par service, redéploiement indépendant |
| Résilience | Un crash peut tout arrêter | Panne limitée au service concerné |
| Complexité d'exploitation | Faible | Plus élevée (découverte, config, réseau, observabilité) |

## 3.3 Migration vers six microservices indépendants (§8)

Le code métier n'a **pas été réécrit** : les classes du monolithe (`com.ecommerce.univ.<domaine>.*`) ont été déplacées dans le service correspondant (`com.ecommerce.<domaine>.*`) en conservant les couches `controller / service / domain / repository / dto / exception` (+ `client` pour OpenFeign).

| Service | Package racine | Contenu repris du monolithe |
|---|---|---|
| `catalogue-service` | `com.ecommerce.catalogue` | `Produit`, `ProduitRepository`, `ProduitService`, `ProduitController`, DTO + mapper, `GlobalExceptionHandler` |
| `commande-service` | `com.ecommerce.commande` | `Commande`, `LigneCommande`, repository, service, controller, DTO + mapper, `CatalogueClient` (Feign) |
| `paiement-service` | `com.ecommerce.paiement` | `Paiement`, repository, service, controller, DTO + mapper, `CommandeClient` (Feign) |
| `gateway-service` | `com.ecommerce.gateway` | `GatewayApplication` + routes `lb://` |
| `discovery-service` | `com.ecommerce.eureka` | `@EnableEurekaServer` |
| `config-service` | `com.ecommerce.config` | `@EnableConfigServer` (backend `native`) |

Chaque service est un **projet Maven autonome** : son propre `pom.xml` **sans POM parent interne au projet** (voir §3.3 bis), son propre Maven Wrapper, sa classe principale, ses ressources et son `Dockerfile`. API REST versionnées (`/api/v1/...`), DTO + mappers, gestion globale des erreurs (`@RestControllerAdvice`), logging SLF4J.

```powershell
cd univ-microservices
foreach ($s in "discovery","config","catalogue","commande","paiement","gateway") {
    cd "$s-service"; .\mvnw.cmd clean package -DskipTests; cd ..
}
```

![Compilation Maven : BUILD SUCCESS pour chaque service](docs/screenshots/t1-04-mvn-clean-package.png)

![Compilation Maven : BUILD SUCCESS pour chaque service](docs/screenshots/t1-04-mvn-clean-package2.png)

![Arborescence microservices dans l'IDE](docs/screenshots/t1-05-arborescence-microservices.png)

## 3.3 bis Choix de l'organisation Maven : POM autonomes

Trois organisations Maven sont possibles pour les six composants :

| Critère | 1. Projet unique | 2. Multi-modules (POM parent) | 3. **POM autonomes** (choix retenu) |
|---|---|---|---|
| POM du projet | 1 seul | 1 parent + 6 enfants | 6 POM de service |
| Versions des dépendances | Communes aux six composants | Héritées (surcharges possibles) | Choisies par chaque service |
| Artefacts Java | 1 JAR commun | 6 JAR | 6 JAR |
| Compilation ciblée | Aucun module séparé | Par module (`-pl … -am`, dépend du parent) | Par projet, sans rien d'autre |
| Déploiement de Catalogue | Pas de JAR dédié | Image dédiée, mais build lié au parent | Image dédiée, **contexte de build = son dossier** |
| Données métier | Base partagée | Une base par service | Une base par service |

Une première version du TD1 utilisait un **POM parent commun** (`ecommerce-parent`) : c'était une architecture **multi-modules** (build depuis la racine avec `-pl <service> -am`). Elle a été remplacée par l'organisation 3 :

* **aucun POM parent interne** : chaque `pom.xml` déclare uniquement le parent *externe* `spring-boot-starter-parent` et importe lui-même le BOM `spring-cloud-dependencies` dans `<dependencyManagement>` ; Spring Boot, Spring Cloud et Java sont donc choisis **par service** ;
* **un Maven Wrapper par service** (`mvnw`, `.mvn/`) : on construit un service sans rien d'autre dans le dépôt ;
* **un `Dockerfile` par service dont le contexte de build est le dossier du service** (`docker build -t catalogue-service:1.0 ./catalogue-service`), sans `COPY` du dépôt entier ni `-pl -am` ;
* un seul dépôt Git contient les six dossiers pour faciliter la correction ; chaque dossier pourrait être extrait dans son propre dépôt sans modification.

### Test d'autonomie de déploiement : faire évoluer Catalogue

Objectif : modifier `catalogue-service` (contrat d'API inchangé), construire et redéployer **uniquement** son image pendant que Commande et Paiement continuent de fonctionner.

```powershell
# 1. modifier catalogue-service (ex. ajouter une ligne de log ou un champ non utilisé par les autres), puis :
docker build -t catalogue-service:1.1 ./catalogue-service
# 2. (Compose) changer image: catalogue-service:1.1 dans docker-compose.yaml, puis ne redéployer QUE ce service :
docker compose up -d --no-deps catalogue-service
docker compose ps                                  # commande-service et paiement-service : uptime inchangé
# 3. vérifier que la prise de commande fonctionne toujours
curl.exe -X POST http://localhost:9000/api/v1/commandes -H "Content-Type: application/json" -d "@tests/commande.json"
```

Équivalent Kubernetes : `minikube image load catalogue-service:1.1` puis `kubectl set image deployment/catalogue-service catalogue-service=catalogue-service:1.1` et `kubectl rollout status deployment/catalogue-service` ; les autres Pods ne sont pas recréés.

![Redéploiement du seul catalogue-service : uptimes des autres conteneurs inchangés et commande créée](docs/screenshots/t1-23-test-autonomie-catalogue.png)

## 3.4 Communication et configuration (§9)

* **Eureka Server** (`discovery-service`) : `register-with-eureka=false`, `fetch-registry=false`. Les autres services s'enregistrent via `eureka.client.service-url.defaultZone`.
* **Spring Cloud Gateway** (`gateway-service`) : point d'entrée unique, routes `lb://<nom-logique>` :

  | Route | Chemin | Destination |
  |---|---|---|
  | `catalogue-route` | `/api/v1/produits/**` | `lb://catalogue-service` |
  | `commande-route` | `/api/v1/commandes/**` | `lb://commande-service` |
  | `paiement-route` | `/api/v1/paiements/**` | `lb://paiement-service` |

* **Config Server** (`config-service`) : backend `native`, lit le dossier `configurations/` (un `application.properties` commun + un fichier par service).
* **OpenFeign** : `commande-service → catalogue-service` (`GET /api/v1/produits/{id}`) et `paiement-service → commande-service` (`GET /api/v1/commandes/{id}`).

**Rôle des noms logiques** : `lb://catalogue-service` ne contient aucune adresse. La Gateway et Feign demandent à Eureka les instances disponibles puis répartissent la charge. L'IP/le port d'un service peut changer (redémarrage, réplicas) sans modifier le code appelant.

## 3.5 Gestion des données (§10)

Dans le monolithe, les trois services partageaient la base `ecommerce`. Après migration : **une base PostgreSQL par service** (`catalogue_db`, `commande_db`, `paiement_db`). Les entités ne contiennent **aucune clé étrangère entre services** : `LigneCommande` ne stocke que `produitId` (plus une copie du nom et du prix au moment de la commande), `Paiement` ne stocke que `commandeId`. Lorsqu'un service a besoin d'une donnée d'un autre (le prix d'un produit lors de la création d'une commande, le montant total d'une commande lors d'un paiement), il appelle son **API** via OpenFeign.

**Choix de cohérence :** cohérence **éventuelle** entre services (pas de transaction distribuée). Une commande référence un produit par son identifiant et conserve les valeurs nécessaires au moment de la création ; la copie du nom/prix dans la ligne de commande évite qu'un changement de prix ultérieur modifie une commande passée ; si un service est indisponible, l'appel échoue explicitement et l'opération est rejetée plutôt que de laisser des données incohérentes.

## 3.6 Installation de Docker (§11)

```powershell
docker --version
docker info
docker run hello-world
```

![docker --version, docker info et hello-world](docs/screenshots/t1-06-docker-installation.png)

`hello-world` : le client contacte le démon, qui télécharge l'image depuis Docker Hub, crée un conteneur qui affiche son message puis se termine. Cela prouve que le moteur, le réseau et l'accès au registre fonctionnent.

## 3.7 Dockerfiles (§12)

Chaque service a un `Dockerfile` **multi-étapes** dans son propre dossier :

```dockerfile
# Étape 1 : compilation (Maven Wrapper propre au service)
FROM eclipse-temurin:27-jdk AS build
WORKDIR /app
COPY .mvn .mvn
COPY mvnw pom.xml ./
COPY src src
RUN --mount=type=cache,target=/root/.m2 chmod +x mvnw && ./mvnw clean package -DskipTests

# Étape 2 : exécution (JRE seul, image plus légère)
FROM eclipse-temurin:27-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE 8081
ENTRYPOINT ["java", "-jar", "app.jar"]
```

* Le **contexte de build est le dossier du service** : l'image se construit sans le reste du dépôt (pas de POM parent à copier).
* **Pourquoi une image par service ?** Chaque service a son cycle de vie, son port, sa charge et ses dépendances. Une image par service permet de le reconstruire, versionner, déployer, mettre à l'échelle et redémarrer **sans toucher aux autres**.

## 3.8 Construction des images (§13)

Depuis le dossier de chaque microservice (ou avec le script `build-all.ps1`) :

```powershell
cd discovery-service; docker build -t discovery-service:1.0 .; cd ..
cd config-service;    docker build -t config-service:1.0 .;    cd ..
cd catalogue-service; docker build -t catalogue-service:1.0 .; cd ..
cd commande-service;  docker build -t commande-service:1.0 .;  cd ..
cd paiement-service;  docker build -t paiement-service:1.0 .;  cd ..
cd gateway-service;   docker build -t gateway-service:1.0 .;   cd ..
docker images
```

![Construction d'une image](docs/screenshots/t1-07-docker-build.png)

![docker images : six images, tags 1.0 et tailles](docs/screenshots/t1-08-docker-images.png)

_Comparaison des tailles : …_ (les six images partagent la même couche de base `eclipse-temurin:27-jre` ; la taille dépend surtout du JAR : Gateway/Eureka/Config plus légers que les services avec JPA + PostgreSQL.)

## 3.9 Exécution individuelle des conteneurs (§14)

```powershell
docker network create ecommerce-net

# 1) Infrastructure
docker run -d --name discovery-service --network ecommerce-net -p 8761:8761 discovery-service:1.0
docker run -d --name config-service --network ecommerce-net -p 8888:8888 `
  -e SPRING_PROFILES_ACTIVE=native `
  -e SPRING_CLOUD_CONFIG_SERVER_NATIVE_SEARCH_LOCATIONS=file:/app/configurations/ `
  -v "${PWD}/configurations:/app/configurations:ro" config-service:1.0

# 2) Bases de données
docker run -d --name catalogue-db --network ecommerce-net -e POSTGRES_DB=catalogue_db -e POSTGRES_USER=ecommerce_user -e POSTGRES_PASSWORD=1234 postgres:16-alpine
docker run -d --name commande-db  --network ecommerce-net -e POSTGRES_DB=commande_db  -e POSTGRES_USER=ecommerce_user -e POSTGRES_PASSWORD=1234 postgres:16-alpine
docker run -d --name paiement-db  --network ecommerce-net -e POSTGRES_DB=paiement_db  -e POSTGRES_USER=ecommerce_user -e POSTGRES_PASSWORD=1234 postgres:16-alpine

# 3) Services métier puis Gateway
docker run -d --name catalogue-service --network ecommerce-net -p 8081:8081 -e SPRING_PROFILES_ACTIVE=docker -e DB_USER=ecommerce_user -e DB_PASSWORD=1234 catalogue-service:1.0
docker run -d --name commande-service  --network ecommerce-net -p 8082:8082 -e SPRING_PROFILES_ACTIVE=docker -e DB_USER=ecommerce_user -e DB_PASSWORD=1234 commande-service:1.0
docker run -d --name paiement-service  --network ecommerce-net -p 8083:8083 -e SPRING_PROFILES_ACTIVE=docker -e DB_USER=ecommerce_user -e DB_PASSWORD=1234 paiement-service:1.0
docker run -d --name gateway-service   --network ecommerce-net -p 9000:9000 -e SPRING_PROFILES_ACTIVE=docker gateway-service:1.0

docker ps
docker logs catalogue-service
```

![docker ps : conteneurs lancés individuellement](docs/screenshots/t1-09-docker-run-ps.png)

![docker logs d'un service](docs/screenshots/t1-10-docker-logs.png)

![Dashboard Eureka — conteneurs lancés individuellement](docs/screenshots/t1-11-eureka-run-individuel.png)

**Pourquoi `localhost` ne désigne pas un autre conteneur ?** Chaque conteneur a sa propre pile réseau : `localhost` (127.0.0.1) désigne **le conteneur lui-même**. Pour joindre `discovery-service` ou `catalogue-db`, il faut utiliser leur **nom DNS** sur le réseau Docker utilisateur (`discovery-service:8761`, `catalogue-db:5432`). C'est pourquoi le profil `docker` utilise `jdbc:postgresql://catalogue-db:5432/catalogue_db`.

Nettoyage avant la suite : `docker rm -f $(docker ps -aq)` puis `docker network rm ecommerce-net`.

## 3.10 Docker Compose (§15)

```powershell
docker compose version
docker compose up -d --build
docker compose ps
```

`docker-compose.yaml` (chaque service a pour contexte de build son propre dossier) déclare : 3 bases PostgreSQL, `discovery-service`, `config-service`, `catalogue-service`, `commande-service`, `paiement-service`, `gateway-service`, un réseau `ecommerce-network` (DNS interne : `discovery-service:8761`, `config-service:8888`, `catalogue-db:5432`…), `depends_on` (avec `condition: service_healthy` pour les bases) et le profil Spring `docker`. Les identifiants viennent du fichier `.env` (`DB_USER`, `DB_PASSWORD`).

![docker compose version, up et ps](docs/screenshots/t1-12-compose-up-ps.png)

| Vérification | URL | Capture |
|---|---|---|
| Eureka | <http://localhost:8761> | ![Eureka](docs/screenshots/t1-13-eureka-compose.png) |
| Config Server | <http://localhost:8888/catalogue-service/default> | ![Config](docs/screenshots/t1-14-config-server.png) |
| API via Gateway | <http://localhost:9000/api/v1/produits> | ![API](docs/screenshots/t1-15-api-gateway.png) |

Jeu de test (PowerShell — `curl.exe`, pas l'alias `curl`) :

```powershell
curl.exe -X POST http://localhost:9000/api/v1/produits  -H "Content-Type: application/json" -d "@tests/produit.json"
curl.exe -X POST http://localhost:9000/api/v1/commandes -H "Content-Type: application/json" -d "@tests/commande.json"
curl.exe -X POST http://localhost:9000/api/v1/paiements -H "Content-Type: application/json" -d "@tests/paiement.json"
curl.exe http://localhost:9000/api/v1/produits
curl.exe http://localhost:9000/api/v1/commandes
curl.exe http://localhost:9000/api/v1/paiements
```

![Tests des trois API (POST puis GET)](docs/screenshots/t1-16-tests-api-trois-routes.png)

## 3.11 Persistance (§16)

Une base PostgreSQL par service métier, un volume nommé par base (`catalogue-data`, `commande-data`, `paiement-data`) et des identifiants fournis par variables d'environnement (`.env`).

```powershell
docker volume ls
docker compose restart
curl.exe http://localhost:9000/api/v1/produits    # les données sont toujours là
```

![Volumes Docker et données conservées après redémarrage](docs/screenshots/t1-17-persistance-volumes.png)

## 3.12 Healthchecks et supervision (§17)

Spring Boot Actuator est ajouté à chaque service (`spring-boot-starter-actuator`) ; `/actuator/health` est exposé. Les bases ont un `healthcheck` Compose (`pg_isready`) et les services métier attendent leur base (`condition: service_healthy`).

```powershell
curl.exe http://localhost:8081/actuator/health
docker compose stop catalogue-service
curl.exe http://localhost:9000/api/v1/produits      # erreur 5xx via la Gateway
curl.exe http://localhost:9000/api/v1/commandes     # les autres routes continuent de répondre
docker compose start catalogue-service
docker compose logs -f
```

![Actuator health](docs/screenshots/t1-18-actuator-health.png)

![Arrêt de catalogue-service : état dans Eureka et réponse de la Gateway](docs/screenshots/t1-19-arret-catalogue-eureka.png)

## 3.13 Build automatique, redéploiement et arrêt (§18)

Le fichier utilise `build:` (contexte `.`, Dockerfile du service) **et** `image: <service>:1.0` : `docker compose build` produit donc les mêmes images taguées que celles du §3.8.

```powershell
# Redéploiement indépendant d'un seul microservice
docker compose up -d --build catalogue-service
docker compose ps

# Arrêt propre SANS supprimer les volumes
docker compose down
```

![Redéploiement indépendant de catalogue-service](docs/screenshots/t1-20-redeploiement-independant.png)

![docker compose down — volumes conservés (docker volume ls)](docs/screenshots/t1-21-compose-down.png)

## 3.14 Publication des images sur Docker Hub

Les six images sont publiées sur Docker Hub afin de pouvoir être récupérées et exécutées sans reconstruire le projet.

**Espace Docker Hub : https://hub.docker.com/repositories/mehdi019**

```powershell
docker login

$u = "mehdi019"
foreach ($s in "discovery","config","catalogue","commande","paiement","gateway") {
  docker tag  "$s-service:1.0" "$u/$s-service:1.0"
  docker push "$u/$s-service:1.0"
}
```

| Service | Image Docker Hub |
|---|---|
| discovery-service | `mehdi019/discovery-service:1.0` |
| config-service | `mehdi019/config-service:1.0` |
| catalogue-service | `mehdi019/catalogue-service:1.0` |
| commande-service | `mehdi019/commande-service:1.0` |
| paiement-service | `mehdi019/paiement-service:1.0` |
| gateway-service | `mehdi019/gateway-service:1.0` |

Récupération d'une image : `docker pull mehdi019/catalogue-service:1.0`

![Espace Docker Hub : six images publiées](docs/screenshots/t1-22-dockerhub.png)

> Les manifests Kubernetes et le `docker-compose.yaml` utilisent les images locales `<service>:1.0`. Pour utiliser les images Docker Hub à la place, remplacer `image: <service>:1.0` par `image: mehdi019/<service>:1.0`.


---

# 4. TD n°2 — Déploiement Kubernetes avec Minikube

## 4.1 Phase 1 — Analyse de l'architecture issue du TD n°1

Les six applications (`discovery-service`, `config-service`, `catalogue-service`, `commande-service`, `paiement-service`, `gateway-service`) existent dans `univ-microservices/`, chacune avec son `pom.xml`, sa configuration et son `Dockerfile` (donc son image).

### Architecture cible dans Kubernetes

```mermaid
flowchart TB
    USER([Navigateur / curl]) -->|http://127.0.0.1/api/...| ING[Ingress nginx]
    subgraph K8S[Cluster Minikube - namespace default]
        ING --> SGW{{Service gateway-service :9000}} --> PGW[Pod gateway-service]
        PGW -->|lb:// via Eureka| SCA{{Service catalogue-service :8081}} & SCO{{Service commande-service :8082}} & SPA{{Service paiement-service :8083}}
        SCA --> PCA[Pod catalogue] --> SDBC{{Service catalogue-db :5432}} --> PDBC[Pod PostgreSQL] --- PVC1[(PVC catalogue-db-pvc)]
        SCO --> PCO[Pod commande] --> SDBO{{Service commande-db :5432}} --> PDBO[Pod PostgreSQL] --- PVC2[(PVC commande-db-pvc)]
        SPA --> PPA[Pod paiement] --> SDBP{{Service paiement-db :5432}} --> PDBP[Pod PostgreSQL] --- PVC3[(PVC paiement-db-pvc)]
        PGW & PCA & PCO & PPA -.-> SEU{{Service discovery-service :8761}} --> PEU[Pod Eureka]
        PGW & PCA & PCO & PPA -.-> SCF{{Service config-service :8888}} --> PCF[Pod Config Server] --- CM[(ConfigMap config-repo)]
        SEC[(Secret db-credentials)] -.-> PCA & PCO & PPA & PDBC & PDBO & PDBP
        CM2[(ConfigMap apps-config)] -.-> PGW & PCA & PCO & PPA
    end
```

### Docker Compose (TD1) vs Kubernetes (TD2)

| Aspect | Docker Compose | Kubernetes |
|---|---|---|
| Portée | Une machine, développement/démo | Cluster (ici 1 nœud Minikube), production |
| Unité | Conteneur / service | Pod (1+ conteneurs) géré par un Deployment |
| Réseau / DNS | Réseau bridge, nom de service | `Service` (ClusterIP) = IP + DNS stables devant des Pods éphémères |
| Redémarrage | `restart: unless-stopped` | Boucle de réconciliation : le Deployment recrée les Pods disparus |
| Mise à l'échelle | `--scale` manuel | `replicas`, `kubectl scale`, HPA |
| Mise à jour | Recréation du conteneur | Rolling update, rollback |
| Santé | `healthcheck` + `depends_on` | Probes `startup/readiness/liveness` (le trafic ne va qu'aux Pods *Ready*) |
| Config / secrets | `.env`, `environment` | ConfigMap, Secret (objets de l'API) |
| Persistance | Volumes nommés | PV / PVC / StorageClass |
| Exposition | `ports:` | Service NodePort / LoadBalancer / Ingress |
| Fichier | 1 `docker-compose.yaml` | Plusieurs manifests YAML (dossier `k8s/`) |

## 4.2 Phase 2 — Préparation de l'environnement

```powershell
docker --version
minikube version
kubectl version --client
docker images
```

![Versions Docker, Minikube, kubectl et images disponibles](docs/screenshots/t2-01-versions-et-images.png)

**Mode d'exécution choisi : driver Docker sur l'hôte** (recommandé). Minikube crée un conteneur « nœud » dans Docker Desktop, sans privilèges particuliers pour l'utilisateur.

**Risques de `docker run --privileged`** (variante « Minikube dans un conteneur ») : le conteneur obtient quasiment tous les droits de l'hôte (tous les devices, désactivation des protections seccomp/AppArmor, capacités noyau complètes). Une faille ou un conteneur compromis peut donc se traduire par une **compromission de l'hôte**. De plus, le montage du socket Docker donne un contrôle total du moteur, et le résultat dépend de l'OS et du moteur (cgroups, WSL2…), il n'est pas portable. À réserver à un laboratoire isolé.

## 4.3 Phase 3 — Création du cluster

Les neuf Pods (6 Java + 3 PostgreSQL) ont besoin de mémoire : on alloue davantage que la valeur par défaut.

```powershell
minikube start --driver=docker --cpus=4 --memory=6144
kubectl get nodes
kubectl get pods -A
```

![minikube start, nœud Ready et Pods système](docs/screenshots/t2-02-minikube-start-nodes-pods.png)

Le **control plane** (API server, etcd, scheduler, controller-manager) décide de l'état souhaité et le fait converger ; le *kubelet* du nœud exécute les Pods. Minikube regroupe control plane et worker dans un seul nœud local : léger, gratuit, isolé, idéal pour les travaux pratiques.

## 4.4 Phase 4 — Dashboard Kubernetes

```powershell
minikube addons enable dashboard
minikube dashboard
```

![Dashboard — état initial du cluster](docs/screenshots/t2-03-dashboard-etat-initial.png)

Le Dashboard donne en un coup d'œil : état/restarts des Pods, événements, logs, variables d'environnement, ressources consommées, relations Deployment → ReplicaSet → Pod, Services et PVC. Cela facilite le diagnostic (ImagePullBackOff, CrashLoopBackOff, probes en échec…).

## 4.5 Phase 5 — Images pour Minikube

Le nœud Minikube est un conteneur avec **son propre moteur Docker/containerd** : il ne voit pas les images du Docker Engine de l'hôte. Il faut donc les charger (ou utiliser un registre).

```powershell
cd univ-microservices
docker compose build            # (ou .\build-all.ps1 / les six docker build du §3.8) -> images <service>:1.0
minikube image load discovery-service:1.0
minikube image load config-service:1.0
minikube image load catalogue-service:1.0
minikube image load commande-service:1.0
minikube image load paiement-service:1.0
minikube image load gateway-service:1.0
minikube image ls | Select-String "service"
```

![minikube image load et minikube image ls](docs/screenshots/t2-04-minikube-image-load.png)

Les tags (`:1.0`) correspondent à ceux des manifests ; avec un tag explicite, `imagePullPolicy: IfNotPresent` utilise l'image chargée localement (avec `:latest` Kubernetes tenterait un pull).

## 4.6 Phase 6 — Manifests Kubernetes (dossier `k8s/`)

| Fichier(s) | Ressource |
|---|---|
| `00-secret.yaml` | Secret `db-credentials` (mot de passe PostgreSQL — valeur de démonstration) |
| `01-configmap-apps.yaml` | ConfigMap `apps-config` (profil, URL Config/Eureka, Actuator, utilisateur BD) |
| `02-configmap-config-repo.yaml` | ConfigMap `config-repo` (dépôt `native` du Config Server) |
| `10/11/12-<service>-db-{pvc,deployment,service}.yaml` | PostgreSQL de catalogue / commande / paiement : PVC + Deployment + Service |
| `20-discovery-service-{deployment,service}.yaml` | Eureka (8761) |
| `21-config-service-{deployment,service}.yaml` | Config Server (8888) |
| `30/31/32-<service>-{deployment,service}.yaml` | catalogue (8081) / commande (8082) / paiement (8083) |
| `40-gateway-service-{deployment,service}.yaml` | Gateway (9000) |
| `50-ingress.yaml` | Ingress → `gateway-service:9000` |
| `optional/` | Services NodePort temporaires (test Phase 10) |

Points de conception :

* **Services `ClusterIP` uniquement** : rien n'est exposé directement, seule la Gateway l'est (via l'Ingress).
* **DNS Kubernetes, jamais `localhost`** : `discovery-service:8761`, `config-service:8888`, `catalogue-db:5432`… Les Services PostgreSQL portent les mêmes noms que les conteneurs du TD1, ce qui permet de **réutiliser le profil Spring `docker`** sans modifier le code.
* **Variables** : `SPRING_PROFILES_ACTIVE=docker`, `SPRING_CONFIG_IMPORT=optional:configserver:http://config-service:8888`, `EUREKA_CLIENT_SERVICE_URL_DEFAULTZONE=http://discovery-service:8761/eureka/` — elles surchargent les valeurs `localhost` des `application.yml`. Le Config Server garde le profil `native` (et **non** `docker`).
* **`EUREKA_INSTANCE_PREFER_IP_ADDRESS=true`** : dans Kubernetes, le *hostname* d'un Pod n'est pas résolvable par les autres Pods ; Eureka doit publier l'IP.
* **Probes** (Actuator) : `startupProbe` (démarrage JVM lent), `readinessProbe` (`/actuator/health/readiness`) et `livenessProbe` (`/actuator/health/liveness`).
* **`initContainer wait-for-db`** sur les services métier : attend que PostgreSQL accepte les connexions (l'ordre des fichiers YAML ne garantit pas l'état *Ready*).
* **Ressources** : requests/limits mémoire pour éviter qu'un Pod ne sature le nœud ; `JAVA_TOOL_OPTIONS=-XX:MaxRAMPercentage=65`.

Extrait — `Deployment` de catalogue-service : voir [`k8s/30-catalogue-service-deployment.yaml`](univ-microservices/k8s/30-catalogue-service-deployment.yaml).

**Différences :** un **Pod** est l'unité d'exécution éphémère ; un **Deployment** déclare l'état souhaité (image, nombre de réplicas) et recrée/mets à jour les Pods ; un **Service** donne une IP et un nom DNS stables et répartit la charge entre les Pods sélectionnés ; un **Ingress** est une règle HTTP (hôte/chemin) d'entrée dans le cluster, appliquée par un contrôleur (nginx). **Les labels du Pod doivent correspondre au `selector`** car c'est le seul lien entre un Deployment (ou un Service) et ses Pods : sans correspondance, le Deployment est refusé / le Service n'a aucun endpoint.

## 4.7 Phase 7 — Configuration et communication interservices

* Config Server et Eureka atteints par DNS (`config-service:8888`, `discovery-service:8761`).
* Routes Gateway conservées : `/api/v1/produits`, `/api/v1/commandes`, `/api/v1/paiements`.
* Appels OpenFeign conservés : commande → catalogue, paiement → commande (résolution du nom logique par Eureka).

**Rôles :** le *Service Kubernetes* donne un point d'accès réseau stable à un ensemble de Pods ; *Eureka* est l'annuaire **applicatif** (qui est enregistré, avec quelle IP, côté Spring) et sert à la résolution des noms logiques `lb://` / Feign ; *Spring Cloud Gateway* est le point d'entrée **applicatif** (routage par chemin, filtres, équilibrage client). Ils sont complémentaires, avec un recouvrement fonctionnel (K8s pourrait suffire à la découverte — ici Eureka est conservé car il fait partie du sujet).

## 4.8 Phase 8 — PostgreSQL, Secrets, ConfigMaps et persistance

Trois PostgreSQL indépendants (`catalogue-db`, `commande-db`, `paiement-db`), chacun avec son Service interne et son PVC. Le **mot de passe** est dans le Secret `db-credentials`, l'**utilisateur** dans la ConfigMap `apps-config`. Les URL JDBC (`jdbc:postgresql://catalogue-db:5432/catalogue_db`) utilisent les noms DNS des Services.

```powershell
kubectl get storageclass
kubectl get pvc
kubectl get secrets
kubectl get configmaps
```

![StorageClass, PVC, Secrets, ConfigMaps](docs/screenshots/t2-05-storageclass-pvc-secrets-configmaps.png)

* **PVC** : demande de stockage persistant faite par un Pod, indépendante du cycle de vie du Pod. **Secret** : données sensibles (mots de passe) distribuées au Pod (encodées base64, pas chiffrées par défaut : protéger avec RBAC/chiffrement au repos). **ConfigMap** : paramètres non sensibles.
* **Pas de `localhost` dans l'URL JDBC** : `localhost` est le Pod applicatif lui-même, qui ne contient pas PostgreSQL ; la base est dans un **autre Pod**, joint via son Service.

## 4.9 Phase 9 — Déploiement et validation

```powershell
cd univ-microservices
kubectl apply -f k8s/
kubectl get deployments
kubectl get pods -w          # attendre 1/1 Running partout (3 à 5 min)
kubectl get svc
kubectl get pvc
kubectl get events --sort-by=.metadata.creationTimestamp
```

![kubectl apply -f k8s/](docs/screenshots/t2-06-kubectl-apply.png)

![Pods Ready, Deployments, Services et PVC](docs/screenshots/t2-07-pods-ready-svc-pvc.png)

![Dashboard — workloads (Deployments / Pods verts)](docs/screenshots/t2-08-dashboard-workloads.png)

Vérifier la **disponibilité réelle** (pas seulement `Running`) : colonne `READY 1/1`, événements sans erreur de probe, enregistrement dans Eureka :

```powershell
kubectl port-forward svc/discovery-service 8761:8761     # puis http://localhost:8761
kubectl port-forward svc/config-service 8888:8888        # puis http://localhost:8888/catalogue-service/default
```

![Eureka : catalogue, commande, paiement, gateway (et config) enregistrés](docs/screenshots/t2-09-eureka-kubernetes.png)

![Config Server dans Kubernetes](docs/screenshots/t2-10-config-server-kubernetes.png)

## 4.10 Phase 10 — NodePort puis Ingress

**a) Test temporaire (port-forward ou NodePort)**

```powershell
kubectl port-forward svc/gateway-service 9000:9000
curl.exe http://localhost:9000/api/v1/produits
curl.exe http://localhost:9000/api/v1/commandes
curl.exe http://localhost:9000/api/v1/paiements
```

![Les trois routes via port-forward](docs/screenshots/t2-11-routes-port-forward.png)

**b) Ingress**

```powershell
minikube addons enable ingress
kubectl get pods -n ingress-nginx        # attendre le contrôleur Running
kubectl apply -f k8s/50-ingress.yaml
kubectl get ingress
minikube ip
```

Avec le driver Docker sous Windows, l'IP de `minikube ip` n'est pas joignable depuis l'hôte : ouvrir un **second terminal** et lancer `minikube tunnel` (laisser ouvert), puis tester sur `127.0.0.1` :

```powershell
curl.exe http://127.0.0.1/api/v1/produits
curl.exe http://127.0.0.1/api/v1/commandes
curl.exe http://127.0.0.1/api/v1/paiements
```

![Addon Ingress, kubectl get ingress, minikube ip](docs/screenshots/t2-12-ingress-get.png)

![Les trois routes via l'Ingress (minikube tunnel)](docs/screenshots/t2-13-routes-ingress.png)

**Questions :**

* *Ingress vs plusieurs NodePorts* : un seul point d'entrée HTTP (80/443) avec routage par hôte/chemin, terminaison TLS, et pas de ports 30000-32767 à gérer service par service.
* *Ingress vs API Gateway* : l'Ingress est une **ressource d'infrastructure** (couche 7 générique, routage vers des Services du cluster). La Gateway est un **composant applicatif** (filtres, authentification, limitation de débit, routage via Eureka). Ici : Internet → Ingress → Gateway → microservices.

## 4.11 Phase 11 — Observabilité, résilience, montée en charge

```powershell
kubectl logs deployment/gateway-service
kubectl logs deployment/catalogue-service
kubectl logs deployment/commande-service
kubectl logs deployment/paiement-service
```

![Logs de la Gateway et des services métier](docs/screenshots/t2-14-logs.png)

**Diagnostic avec `describe`** — provoquer volontairement une erreur (ex. `kubectl set image deployment/paiement-service paiement-service=paiement-service:9.9`), observer `ImagePullBackOff`, puis corriger (`kubectl rollout undo deployment/paiement-service`) :

```powershell
kubectl describe pod <nom-du-pod>
```

![kubectl describe pod : événements d'un Pod en erreur](docs/screenshots/t2-15-describe-pod-erreur.png)

**Auto-guérison** — supprimer un Pod applicatif :

```powershell
kubectl delete pod -l app=catalogue-service
kubectl get pods -w
```

![Pod supprimé puis recréé par le Deployment](docs/screenshots/t2-16-pod-recree.png)

**Montée en charge** (service *stateless*) :

```powershell
kubectl scale deployment/catalogue-service --replicas=2
kubectl get pods -o wide
```

![Deux réplicas de catalogue-service](docs/screenshots/t2-17-scale-2-replicas.png)

**Indisponibilité temporaire d'un service métier :**

```powershell
kubectl scale deployment/catalogue-service --replicas=0
curl.exe http://127.0.0.1/api/v1/produits        # erreur via la Gateway
curl.exe http://127.0.0.1/api/v1/commandes       # GET lit sa propre base : OK ; un POST (appel Feign vers catalogue) échoue
kubectl scale deployment/catalogue-service --replicas=1
```

![Comportement lors de l'arrêt du catalogue](docs/screenshots/t2-18-arret-catalogue.png)

**Persistance PostgreSQL** — supprimer le Pod de base puis vérifier que les données subsistent :

```powershell
kubectl delete pod -l app=catalogue-db
kubectl get pods -w
curl.exe http://127.0.0.1/api/v1/produits        # les produits créés sont toujours présents
```

![Persistance après recréation du Pod PostgreSQL](docs/screenshots/t2-19-persistance-postgres.png)

**Limites de la haute disponibilité sur Minikube mono-nœud :** un seul nœud = **point de défaillance unique** (si le nœud/VM tombe, tout tombe) ; un seul control plane et un seul etcd ; le volume `hostPath` est local au nœud ; deux réplicas sur le même nœud ne protègent pas d'une panne matérielle ; pas de répartition par zones ni de vrai test de basculement ; PostgreSQL reste à une seule instance (pas de réplication).

## 4.12 Phase 12 — Nettoyage et arrêt

```powershell
# Supprime toutes les ressources SAUF les PVC (étiquetés data=persistent) : les données sont conservées
kubectl delete -f k8s/ -l "data!=persistent"
kubectl get pvc                      # les 3 PVC existent toujours
minikube stop
```

![Nettoyage et arrêt de Minikube](docs/screenshots/t2-20-nettoyage-arret.png)

| Action | Effet |
|---|---|
| Supprimer un **Deployment** | Supprime le ReplicaSet et les Pods ; Services, PVC, Secrets restent. L'application n'est plus servie. |
| Supprimer un **PVC** | Libère le stockage ; avec la `reclaimPolicy: Delete` du StorageClass de Minikube, **les données sont perdues**. |
| **Arrêter le cluster** (`minikube stop`) | Arrête le nœud sans rien supprimer : ressources et volumes sont conservés et retrouvés au prochain `minikube start`. |

> Les trois PVC portent le label `data: persistent` : la commande ci-dessus les épargne. Pour tout supprimer, y compris les données : `kubectl delete -f k8s/`.

---

# 5. Comparaisons et conclusion

## Docker Compose (TD1) vs Kubernetes (TD2)

Voir le tableau du §4.1. En synthèse : Compose est parfait pour **développer et démontrer** l'architecture sur une machine ; Kubernetes ajoute **l'auto-guérison, les probes, le rolling update, la mise à l'échelle déclarative, la gestion native des Secrets/ConfigMaps/volumes et l'exposition par Ingress**, au prix d'une complexité (plus de fichiers, de concepts, de ressources) nettement supérieure.

## Résultat

L'application e-commerce « univ » est répartie en **six microservices autonomes** (un POM, une image Docker, un cycle de déploiement chacun), avec découverte de services (Eureka), configuration centralisée (Config Server), Gateway, communication interservices (OpenFeign), **une base PostgreSQL dédiée par service métier**, orchestrée localement par Docker Compose (TD1) puis déployée, exposée et administrée dans Kubernetes/Minikube (TD2).

**Améliorations possibles :** tests unitaires et d'intégration (Testcontainers), résilience (Resilience4j : circuit breaker, timeouts, retry), tracing distribué (Micrometer Tracing + Zipkin), métriques (Prometheus/Grafana), pipeline CI/CD, Config Server sur un dépôt Git, Secrets externalisés (Sealed Secrets / Vault), HPA.

---

# 6. Difficultés rencontrées et solutions

<!-- ADAPTE ce tableau à ce que tu as réellement vécu : garde les lignes pertinentes, supprime les autres. -->

| Problème | Cause | Solution |
|---|---|---|
| `package com.netflix.discovery.shared.transport.jersey3 does not exist` / incompatibilité Eureka avec Spring Boot 4 | Le client Eureka a besoin du transport Jersey 3 | Dépendance `eureka-client-jersey3` + classe `EurekaTransportConfig` (bean `Jersey3TransportClientFactories`) dans les services clients |
| Service qui cherche Eureka/Config/PostgreSQL sur `localhost` dans un conteneur | `localhost` = le conteneur lui-même | Noms DNS (`discovery-service`, `catalogue-db`…) via un profil `docker` et des variables d'environnement |
| Config Server « Git URI » introuvable | Backend par défaut = Git | Profil `native` + `search-locations` vers `configurations/` (volume Compose / ConfigMap Kubernetes) |
| Le Config Server perd son profil `native` dans Kubernetes | `SPRING_PROFILES_ACTIVE=docker` écrase `spring.profiles.active=native` | Variables dédiées pour `config-service` (profil `native`) |
| Architecture « multi-modules » au lieu de microservices autonomes (remarque de l'enseignant) | POM parent `ecommerce-parent` commun + build depuis la racine (`-pl … -am`) | 6 POM autonomes sans parent interne, un `mvnw` et un contexte Docker par service (§3.3 bis) |
| `exec ./mvnw: no such file` / `bad interpreter` au build Docker sous Windows | `mvnw` converti en CRLF par Git | `.gitattributes` : `mvnw text eol=lf` |
| `ImagePullBackOff` / `ErrImagePull` dans Minikube | Les images sont dans Docker de l'hôte, pas dans Minikube | `minikube image load <image>:1.0` + `imagePullPolicy: IfNotPresent` |
| Services Eureka injoignables entre Pods (hostname non résolvable) | Eureka publie le hostname du Pod | `EUREKA_INSTANCE_PREFER_IP_ADDRESS=true` |
| `CrashLoopBackOff` au démarrage des services métier | PostgreSQL pas encore prêt (l'ordre `kubectl apply` ne garantit pas *Ready*) | `initContainer wait-for-db` + probes `startup/readiness` |
| Pods tués par OOM / cluster lent | 9 Pods dont 6 JVM sur le nœud Minikube | `minikube start --memory=6144 --cpus=4`, limites mémoire, `MaxRAMPercentage`, `SerialGC` |
| Ingress inaccessible sous Windows (driver Docker) | L'IP du nœud n'est pas routable depuis l'hôte | `minikube tunnel` + accès via `127.0.0.1` |

---

# 7. Annexe — Réponses théoriques

## Partie 1 — Compréhension

1. **Architecture microservices** : style d'architecture qui découpe une application en petits services autonomes, organisés autour de capacités métier, déployables indépendamment, communiquant par API légères (REST, messages) et possédant chacun ses données.
2. **Trois avantages** : déploiement et évolution indépendants ; mise à l'échelle ciblée par service ; résilience (isolation des pannes) et liberté technologique par équipe/service.
3. **Monolithe vs microservices** : le monolithe est un seul artefact déployé en bloc (couplage fort, une base commune, scalabilité globale) ; les microservices sont plusieurs artefacts indépendants, avec bases séparées, mais une complexité d'exploitation et de communication accrue (réseau, cohérence, observabilité).
4. **Conteneurisation et microservices** : chaque service est empaqueté avec ses dépendances dans une image portable et isolée → démarrage rapide, environnements identiques (dev/test/prod), densité élevée, déploiement automatisable pour des dizaines de services.
5. **Conteneurs vs machines virtuelles** : les conteneurs partagent le noyau de l'hôte (pas d'OS invité complet) → plus légers (Mo vs Go), démarrage en secondes, meilleure densité, moins de ressources ; les VM offrent une isolation plus forte (noyau distinct).

## Partie 2 — Docker

1. **Rôle** : emballer chaque microservice avec son runtime et ses dépendances, l'exécuter de façon isolée et reproductible, et fournir réseau, volumes et registre d'images.
2. **Contenu d'un conteneur** : le processus de l'application, ses bibliothèques/runtime (ici JRE + JAR), sa configuration et un système de fichiers isolé (couches de l'image + couche inscriptible) ; il partage le noyau de l'hôte.
3. **Image vs conteneur** : l'image est un modèle **immuable** (couches en lecture seule, construit par `docker build`) ; le conteneur est une **instance en exécution** de cette image (avec une couche inscriptible).
4. **Avantages** : *portabilité* (« build once, run anywhere ») ; *reproductibilité* (même image = même comportement, versionnée par tag) ; *déploiement* rapide, simple à automatiser, retour arrière par changement de tag.

## Partie 3 — Docker Compose

1. Décrire et lancer **toute une application multi-conteneurs** en un seul fichier et une seule commande (`up`), avec réseau, volumes, variables et dépendances.
2. Une application e-commerce : gateway + services catalogue/commande/paiement + 3 bases PostgreSQL + Eureka + Config Server (cas de ce projet) ; ou WordPress + MySQL.
3. Il permet de **simuler localement une architecture distribuée** (réseau interne et DNS entre services, ordre de démarrage, persistance, redémarrages).

## Partie 4 — Kubernetes

1. Docker seul ne fournit pas, sur plusieurs machines : auto-guérison, mise à l'échelle automatique, rolling updates/rollbacks, équilibrage de charge, découverte de services, gestion centralisée des secrets/configurations, planification sur un cluster, haute disponibilité.
2. **Pod** : plus petite unité déployable (1+ conteneurs partageant réseau et volumes). **Deployment** : déclare l'état souhaité (image, réplicas) et gère mises à jour/auto-guérison des Pods. **Service** : point d'accès stable (IP/DNS) et équilibrage vers un ensemble de Pods. **PVC** : demande de stockage persistant. **Secret** : données sensibles. **ConfigMap** : configuration non sensible.
3. **Rolling update** : remplacement progressif des Pods par la nouvelle version, sans interruption. **Auto-scaling** : ajustement automatique du nombre de Pods selon la charge (HPA). **Haute disponibilité** : redondance (réplicas sur plusieurs nœuds/zones, control plane répliqué) pour tolérer la panne d'un composant.

## Partie 5 — Avancé

1. **Docker vs Kubernetes** : Docker construit et exécute des conteneurs (sur une machine) ; Kubernetes **orchestre** des conteneurs sur un cluster (déploiement, réseau, scaling, auto-guérison). Ils sont complémentaires.
2. **Monolithe modulaire vs microservices** : le monolithe modulaire sépare le code en modules internes mais reste un **seul déploiement** (simple, performant, appels en mémoire, transactions ACID) ; les microservices séparent aussi le **déploiement et les données** (autonomie, scalabilité fine) mais ajoutent latence réseau, cohérence éventuelle et complexité. Le monolithe modulaire est souvent un bon point de départ.
3. **Problèmes des microservices** : latence et pannes réseau ; complexité d'exploitation ; cohérence des données distribuées (pas de transaction globale) ; tests d'intégration plus difficiles ; débogage distribué ; versionnement des API ; coût d'infrastructure.
4. **Observabilité** : *logs* (événements détaillés, centralisés), *métriques* (indicateurs numériques : latence, erreurs, CPU — Actuator, Prometheus), *tracing* (suivi d'une requête à travers les services — Micrometer/OpenTelemetry, Zipkin). Ensemble, ils permettent de comprendre l'état et de diagnostiquer.
5. **CI/CD** : automatise compilation, tests, construction d'images, publication dans un registre et déploiement **par service** (pipelines indépendants) ; indispensable pour gérer la multiplication des services de façon fiable et rapide.
