# Build : docker build -f reconciliation-service/Dockerfile -t dop/reconciliation-service .   (depuis la racine)

# ---------- Étape 1 : compilation ----------
FROM maven:3.10.2-eclipse-temurin-27 AS build
WORKDIR /build
COPY . .
RUN --mount=type=cache,target=/root/.m2 mvn -B --no-transfer-progress package -DskipTests

# ---------- Étape 2 : image finale ----------
FROM eclipse-temurin:21-jre-noble
RUN apt-get update && apt-get upgrade -y && apt-get install -y --no-install-recommends curl \
    && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 app
WORKDIR /app
COPY --from=build /build/reconciliation-service/target/reconciliation-service-*.jar app.jar
USER 10001
EXPOSE 8086
ENTRYPOINT ["java","-jar","/app/app.jar"]
