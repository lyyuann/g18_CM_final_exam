package com.cloudnative.taskservice.model;

import org.junit.jupiter.api.Test;

import java.time.LocalDateTime;

import static org.assertj.core.api.Assertions.assertThat;

/**
 * Task 实体生命周期回调（@PrePersist / @PreUpdate）单元测试。
 * 纯 JUnit 测试, 不加载 Spring 上下文, 直接调用回调方法验证字段填充逻辑。
 */
public class TaskTest {

    // T13 测试场景: @PrePersist onCreate() 在 status/priority 为空时填充默认值 PENDING/3, 并填充 createdAt/updatedAt
    @Test
    public void testOnCreateFillsDefaultsAndTimestampsWhenFieldsNull() {
        Task task = new Task();
        task.setTitle("纯实体测试");

        task.onCreate();

        assertThat(task.getStatus()).isEqualTo("PENDING");
        assertThat(task.getPriority()).isEqualTo(3);
        assertThat(task.getCreatedAt()).isNotNull();
        assertThat(task.getUpdatedAt()).isNotNull();
    }

    // T14 测试场景: onCreate() 不覆盖调用方已设置的 status/priority 业务值
    @Test
    public void testOnCreateKeepsExistingStatusAndPriority() {
        Task task = new Task();
        task.setStatus("DONE");
        task.setPriority(1);

        task.onCreate();

        assertThat(task.getStatus()).isEqualTo("DONE");
        assertThat(task.getPriority()).isEqualTo(1);
    }

    // T15 测试场景: @PreUpdate onUpdate() 刷新 updatedAt, 使其晚于创建时的时间戳
    @Test
    public void testOnUpdateRefreshesUpdatedAt() throws InterruptedException {
        Task task = new Task();
        task.onCreate();
        LocalDateTime createdUpdatedAt = task.getUpdatedAt();

        Thread.sleep(5); // 保证时间推进, 避免 LocalDateTime.now() 同一时刻取值
        task.onUpdate();

        assertThat(task.getUpdatedAt()).isNotNull();
        assertThat(task.getUpdatedAt()).isAfter(createdUpdatedAt);
    }
}