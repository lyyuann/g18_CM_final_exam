# ============ Stage 1: Build ============
FROM maven:3.9-eclipse-temurin-17-alpine AS builder
WORKDIR /app
# 配置阿里云 Maven 镜像（国内网络环境加速依赖下载）
RUN mkdir -p /root/.m2 && printf '<settings>\n  <mirrors>\n    <mirror>\n      <id>aliyun</id>\n      <mirrorOf>central</mirrorOf>\n      <url>https://maven.aliyun.com/repository/public</url>\n    </mirror>\n  </mirrors>\n</settings>\n' > /root/.m2/settings.xml
# 先复制 pom.xml 单独下载依赖，利用 Docker layer cache
COPY pom.xml .
RUN mvn dependency:go-offline -B
# 再复制源码编译
COPY src ./src
RUN mvn package -DskipTests -B

# ============ Stage 2: Runtime ============
FROM eclipse-temurin:17-jre-alpine
# 显式指定 UID/GID 1000：busybox adduser -S 隐式分配存在跨版本漂移风险，
# securityContext.runAsUser 需与镜像 USER 确定性对齐
RUN addgroup -g 1000 app && adduser -u 1000 -S -G app -h /home/app app
WORKDIR /app
COPY --from=builder /app/target/*.jar app.jar
# 清理 maven 缓存残留，减小镜像体积
RUN rm -rf /root/.m2
USER app
EXPOSE 8080
# JVM 参数：容器内自适应内存 + 优雅关闭
ENTRYPOINT ["java", "-XX:+UseContainerSupport", "-XX:MaxRAMPercentage=75.0", "-Djava.security.egd=file:/dev/./urandom", "-jar", "app.jar"]
