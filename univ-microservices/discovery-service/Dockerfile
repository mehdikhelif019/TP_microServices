# Image AUTONOME : le contexte de build est le dossier de ce service uniquement.
#   cd discovery-service && docker build -t discovery-service:1.0 .

# Etape 1 : compilation (Maven Wrapper propre au service)
FROM eclipse-temurin:27-jdk AS build
WORKDIR /app
COPY .mvn .mvn
COPY mvnw pom.xml ./
COPY src src
RUN --mount=type=cache,target=/root/.m2 chmod +x mvnw && ./mvnw clean package -DskipTests

# Etape 2 : execution (JRE seul)
FROM eclipse-temurin:27-jre
WORKDIR /app
COPY --from=build /app/target/*.jar app.jar
EXPOSE 8761
ENTRYPOINT ["java", "-jar", "app.jar"]
