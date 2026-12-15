FROM eclipse-temurin:27-jdk AS build
WORKDIR /app

COPY . .

RUN --mount=type=cache,target=/root/.m2 chmod +x mvnw && \
    ./mvnw clean package -pl paiement-service -am -DskipTests

FROM eclipse-temurin:27-jre
WORKDIR /app

COPY --from=build /app/paiement-service/target/*.jar app.jar

EXPOSE 8083

ENTRYPOINT ["java", "-jar", "app.jar"]