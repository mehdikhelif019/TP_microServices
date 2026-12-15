# Étape 1 : compilation
FROM eclipse-temurin:27-jdk AS build

WORKDIR /app

# Copier le projet Maven complet
COPY . .

# Construire le module catalogue et ses dépendances
RUN --mount=type=cache,target=/root/.m2 chmod +x mvnw && \
    ./mvnw clean package -pl catalogue-service -am -DskipTests

# Étape 2 : exécution
FROM eclipse-temurin:27-jre

WORKDIR /app

COPY --from=build /app/catalogue-service/target/*.jar app.jar

EXPOSE 8081

ENTRYPOINT ["java", "-jar", "app.jar"]