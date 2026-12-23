package com.cloudnative.taskservice.controller;

import org.springframework.beans.factory.ObjectProvider;
import org.springframework.boot.info.BuildProperties;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

import java.util.Map;

@RestController
public class HealthController {

    private final BuildProperties buildProperties;

    // ObjectProvider 防御式注入：build-info 未生成时（如 IDE 直接运行）
    // 应用仍可启动，version 显示 unknown
    public HealthController(ObjectProvider<BuildProperties> buildProperties) {
        this.buildProperties = buildProperties.getIfAvailable();
    }

    @GetMapping("/")
    public Map<String, String> root() {
        String version = buildProperties != null ? buildProperties.getVersion() : "unknown";
        return Map.of("service", "task-service", "version", version, "status", "running");
    }
}
