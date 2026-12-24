# ============================================================
# H2 数据库服务器镜像（TCP Server 模式）
# - 数据文件落在 /data（由 PVC task-db-data 提供持久化）
# - 供 task-service 多副本共享访问，替代嵌入式文件模式
#   （嵌入式文件锁跨 Pod 失效，多副本/滚动更新场景会数据损坏）
# - h2 版本 2.2.224：与 Spring Boot 3.2.0 parent 管理版本一致，
#   保证客户端与服务端协议兼容
# ============================================================
FROM eclipse-temurin:17-jre-alpine

# 从阿里云 Maven 镜像拉取 h2 jar（国内网络环境加速）
RUN wget -q -O /opt/h2.jar \
      https://maven.aliyun.com/repository/public/com/h2database/h2/2.2.224/h2-2.2.224.jar \
    && addgroup -g 1000 app \
    && adduser -u 1000 -S -G app -h /home/app app

# 非 root 运行（UID 1000，与 task-service 镜像约定一致）
USER app
EXPOSE 9092
VOLUME ["/data"]

# 参数说明：
#   -tcp -tcpPort 9092   以 TCP Server 模式监听 9092
#   -tcpAllowOthers      允许跨容器/跨 Pod 连接（集群内访问必须）
#   -ifNotExists         首次连接时自动创建数据库（jdbc:h2:tcp://h2-server:9092/tasks）
#   -baseDir /data       数据库文件限定在 /data（PVC 挂载点），防越权写
ENTRYPOINT ["java", "-cp", "/opt/h2.jar", "org.h2.tools.Server", \
            "-tcp", "-tcpPort", "9092", "-tcpAllowOthers", \
            "-ifNotExists", "-baseDir", "/data"]