# syntax=docker/dockerfile:1
# Production-like image: build portfolio.war, then run it the same way the
# VPS does (java -jar portfolio.war). Build context = ../../apps (see compose.yaml).

# ---------- build ----------
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /src

COPY pom.xml ./
COPY src ./src

# Set SKIP_TESTS=false in .env to run the test suite during the build.
ARG SKIP_TESTS=true
RUN --mount=type=cache,target=/root/.m2 \
    mvn -B -ntp package -DskipTests=${SKIP_TESTS}

# ---------- runtime ----------
FROM eclipse-temurin:17-jre

RUN apt-get update \
 && apt-get install -y --no-install-recommends curl \
 && rm -rf /var/lib/apt/lists/*

WORKDIR /app
COPY --from=build /src/target/portfolio.war /app/portfolio.war

# State lives in /data (bind-mounted from ../../data), never inside the image.
RUN mkdir -p /data/database /data/uploads /data/cv && chmod -R 777 /data

ENV SPRING_DATASOURCE_URL=jdbc:sqlite:/data/database/portfolio.db \
    PORTFOLIO_STORAGE_UPLOAD_ROOT=/data/uploads \
    PORTFOLIO_STORAGE_CV_ROOT=/data/cv \
    JAVA_OPTS="-Xms256m -Xmx768m"

EXPOSE 8080

HEALTHCHECK --interval=15s --timeout=3s --start-period=40s --retries=5 \
  CMD curl -fs http://127.0.0.1:8080/actuator/health || exit 1

# SQLite does not create parent folders, so make sure they exist on every start.
ENTRYPOINT ["sh", "-c", "mkdir -p /data/database /data/uploads /data/cv && exec java $JAVA_OPTS -jar /app/portfolio.war"]
