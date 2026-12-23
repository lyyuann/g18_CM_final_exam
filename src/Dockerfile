# ============ Stage 1: Build ============
FROM maven:3.9-eclipse-temurin-17-alpine AS builder
WORKDIR /app
# 先复制 pom.xml 单独下载依赖，利用 Docker layer cache
COPY pom.xml .
RUN mvn dependency:go-offline -B
# 再复制源码编译
COPY src ./src
RUN mvn package -DskipTests -B

# ============ Stage 2: Runtime ============
FROM eclipse-temurin:17-jre-alpine
RUN addgroup -S app && adduser -S app -G app
WORKDIR /app
COPY --from=builder /app/target/*.jar app.jar
# 清理 maven 缓存残留，减小镜像体积
RUN rm -rf /root/.m2
USER app
EXPOSE 8080
# JVM 参数：容器内自适应内存 + 优雅关闭
ENTRYPOINT ["java", "-XX:+UseContainerSupport", "-XX:MaxRAMPercentage=75.0", "-Djava.security.egd=file:/dev/./urandom", "-jar", "app.jar"]
