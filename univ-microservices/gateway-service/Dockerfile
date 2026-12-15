# Étape 1 : Compilation Maven
FROM eclipse-temurin:27-jdk AS build

WORKDIR /app

COPY . .

RUN --mount=type=cache,target=/root/.m2 chmod +x mvnw && \
    ./mvnw clean package -pl gateway-service -am -DskipTests

# Étape 2 : Exécution
FROM eclipse-temurin:27-jre

WORKDIR /app

COPY --from=build /app/gateway-service/target/*.jar app.jar

EXPOSE 9000

ENTRYPOINT ["java", "-jar", "app.jar"]