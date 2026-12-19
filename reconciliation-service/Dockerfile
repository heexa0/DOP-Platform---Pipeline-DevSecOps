# Build : docker build -f reconciliation-service/Dockerfile -t dop/reconciliation-service .   (depuis la racine)

# ---------- Étape 1 : compilation ----------
FROM maven:3.10.2-eclipse-temurin-27 AS build
WORKDIR /build
COPY . .
RUN mvn -B -pl reconciliation-service -am package -DskipTests

# ---------- Étape 2 : image finale ----------
FROM eclipse-temurin:21-jre
RUN useradd --system --uid 10001 app
WORKDIR /app
COPY --from=build /build/reconciliation-service/target/reconciliation-service-*.jar app.jar
USER 10001
EXPOSE 8086
ENTRYPOINT ["java","-jar","/app/app.jar"]
