FROM eclipse-temurin:21-jdk-jammy AS builder

WORKDIR /app

# Copy Maven wrapper so we don't need mvn installed in the image
COPY .mvn/ .mvn/
COPY mvnw .
RUN chmod +x mvnw

# Resolve dependencies first (layer-cached separately from source)
COPY pom.xml .
RUN ./mvnw dependency:resolve -B

# Build the fat jar
COPY src ./src
RUN ./mvnw clean package -DskipTests -B

# Extract layered jar for optimised runtime image
RUN java -Djarmode=layertools -jar target/*.jar extract

FROM eclipse-temurin:21-jre-jammy AS runtime

WORKDIR /app

COPY --from=builder /app/dependencies/ ./
COPY --from=builder /app/spring-boot-loader/ ./
COPY --from=builder /app/snapshot-dependencies/ ./
COPY --from=builder /app/application/ ./
EXPOSE 8080

ENTRYPOINT ["java", "org.springframework.boot.loader.launch.JarLauncher"]