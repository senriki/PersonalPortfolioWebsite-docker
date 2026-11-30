# syntax=docker/dockerfile:1
# Dev image: JDK + Maven only. Source is bind-mounted from ../../apps at runtime
# and started with `mvn spring-boot:run` (JSP edits are live, Java edits need a
# recompile -> devtools restarts the app).
FROM maven:3.9-eclipse-temurin-17

ARG HOST_UID=1000
ARG HOST_GID=1000

# Pre-create the Maven repo mountpoint with the host user's ownership so the
# named volume inherits it and the container can run as a non-root user.
RUN mkdir -p /var/maven/.m2 /data/database /data/uploads /data/cv \
 && chown -R ${HOST_UID}:${HOST_GID} /var/maven /data

ENV MAVEN_CONFIG=/var/maven/.m2 \
    MAVEN_OPTS="-Duser.home=/var/maven"

WORKDIR /workspace
