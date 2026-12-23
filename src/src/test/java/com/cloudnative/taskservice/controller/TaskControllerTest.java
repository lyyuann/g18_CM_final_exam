package com.cloudnative.taskservice.controller;

import com.jayway.jsonpath.JsonPath;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;
import org.springframework.transaction.annotation.Transactional;

import java.nio.charset.StandardCharsets;

import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

/**
 * TaskController REST API 单元测试。
 * 使用 MockMvc + H2 内存数据库（application.yml 中 DB_URL 缺省回落），
 * 每个用例运行在事务中并在结束后回滚，保证用例间数据隔离。
 */
@SpringBootTest
@AutoConfigureMockMvc
@Transactional
public class TaskControllerTest {

    @Autowired
    private MockMvc mockMvc;

    /** 通过 POST 创建一条任务并返回服务端生成的主键 id */
    private Long createTaskAndGetId(String title, String description) throws Exception {
        String body = "{\"title\":\"" + title + "\",\"description\":\"" + description + "\"}";
        MvcResult result = mockMvc.perform(post("/api/tasks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content(body))
                .andExpect(status().isCreated())
                .andReturn();
        String responseBody = result.getResponse().getContentAsString(StandardCharsets.UTF_8);
        Number id = JsonPath.read(responseBody, "$.id");
        return id.longValue();
    }

    // T01 测试场景: POST /api/tasks 创建任务成功, 返回 201, id 非空且 title/description 回显
    @Test
    public void testCreateTaskReturnsCreatedWithIdAndEchoedTitle() throws Exception {
        mockMvc.perform(post("/api/tasks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"学习云计算\",\"description\":\"完成第 3 章实验\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isNotEmpty())
                .andExpect(jsonPath("$.title").value("学习云计算"))
                .andExpect(jsonPath("$.description").value("完成第 3 章实验"));
    }

    // T02 测试场景: POST 创建时请求体未提供 status, @PrePersist 默认填充为 PENDING
    @Test
    public void testCreateTaskDefaultsStatusToPending() throws Exception {
        mockMvc.perform(post("/api/tasks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"默认状态任务\",\"description\":\"未提供 status 字段\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.status").value("PENDING"));
    }

    // T03 测试场景: POST 创建时请求体未提供 priority, @PrePersist 默认填充为 3
    @Test
    public void testCreateTaskDefaultsPriorityToThree() throws Exception {
        mockMvc.perform(post("/api/tasks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"默认优先级任务\",\"description\":\"未提供 priority 字段\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.priority").value(3));
    }

    // T04 测试场景: POST 创建后 createdAt/updatedAt 时间戳由 @PrePersist 自动填充
    @Test
    public void testCreateTaskFillsCreatedAtAndUpdatedAtTimestamps() throws Exception {
        mockMvc.perform(post("/api/tasks")
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"时间戳任务\",\"description\":\"验证时间戳自动填充\"}"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.createdAt").isNotEmpty())
                .andExpect(jsonPath("$.updatedAt").isNotEmpty());
    }

    // T05 测试场景: GET /api/tasks 返回已创建的任务列表, 包含本用例刚创建的数据
    @Test
    public void testListTasksReturnsCreatedTasks() throws Exception {
        createTaskAndGetId("列表任务A", "第一条测试数据");
        createTaskAndGetId("列表任务B", "第二条测试数据");

        mockMvc.perform(get("/api/tasks"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[*].title", hasItem("列表任务A")))
                .andExpect(jsonPath("$[*].title", hasItem("列表任务B")));
    }

    // T06 测试场景: GET /api/tasks/{id} 查询存在的任务, 返回 200 且字段值正确
    @Test
    public void testGetTaskByIdReturnsCorrectFields() throws Exception {
        Long id = createTaskAndGetId("查询任务", "用于单个查询的描述");

        mockMvc.perform(get("/api/tasks/{id}", id))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(id))
                .andExpect(jsonPath("$.title").value("查询任务"))
                .andExpect(jsonPath("$.description").value("用于单个查询的描述"))
                .andExpect(jsonPath("$.status").value("PENDING"))
                .andExpect(jsonPath("$.priority").value(3));
    }

    // T07 测试场景: GET /api/tasks/{id} 查询不存在的任务, 返回 404
    @Test
    public void testGetTaskByIdReturns404WhenNotExists() throws Exception {
        mockMvc.perform(get("/api/tasks/{id}", 999999L))
                .andExpect(status().isNotFound());
    }

    // T08 测试场景: PUT /api/tasks/{id} 更新已存在任务, 返回 200 且 title/description/status/priority 全部生效
    @Test
    public void testUpdateTaskChangesFields() throws Exception {
        Long id = createTaskAndGetId("更新前标题", "更新前描述");

        mockMvc.perform(put("/api/tasks/{id}", id)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"更新后标题\",\"description\":\"更新后描述\",\"status\":\"IN_PROGRESS\",\"priority\":1}"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(id))
                .andExpect(jsonPath("$.title").value("更新后标题"))
                .andExpect(jsonPath("$.description").value("更新后描述"))
                .andExpect(jsonPath("$.status").value("IN_PROGRESS"))
                .andExpect(jsonPath("$.priority").value(1));
    }

    // T09 测试场景: PUT /api/tasks/{id} 更新不存在的任务, 返回 404
    @Test
    public void testUpdateTaskReturns404WhenNotExists() throws Exception {
        mockMvc.perform(put("/api/tasks/{id}", 999999L)
                        .contentType(MediaType.APPLICATION_JSON)
                        .content("{\"title\":\"幽灵任务\",\"description\":\"不存在的任务\"}"))
                .andExpect(status().isNotFound());
    }

    // T10 测试场景: DELETE /api/tasks/{id} 删除已存在任务, 返回 204
    @Test
    public void testDeleteTaskReturnsNoContent() throws Exception {
        Long id = createTaskAndGetId("待删除任务", "即将被删除");

        mockMvc.perform(delete("/api/tasks/{id}", id))
                .andExpect(status().isNoContent());
    }

    // T11 测试场景: DELETE 删除成功后再 GET 同一 id, 返回 404, 验证删除真正生效
    @Test
    public void testGetTaskReturns404AfterDeletion() throws Exception {
        Long id = createTaskAndGetId("已删除任务", "删除后不可再查询");

        mockMvc.perform(delete("/api/tasks/{id}", id))
                .andExpect(status().isNoContent());

        mockMvc.perform(get("/api/tasks/{id}", id))
                .andExpect(status().isNotFound());
    }

    // T12 测试场景: DELETE /api/tasks/{id} 删除不存在的任务, 返回 404
    @Test
    public void testDeleteTaskReturns404WhenNotExists() throws Exception {
        mockMvc.perform(delete("/api/tasks/{id}", 999999L))
                .andExpect(status().isNotFound());
    }
}