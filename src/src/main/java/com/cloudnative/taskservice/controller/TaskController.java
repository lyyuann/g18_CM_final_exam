package com.cloudnative.taskservice.controller;

import com.cloudnative.taskservice.model.Task;
import com.cloudnative.taskservice.repository.TaskRepository;
import io.micrometer.core.instrument.Counter;
import io.micrometer.core.instrument.MeterRegistry;
import io.micrometer.core.instrument.Timer;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.web.bind.annotation.*;

import java.util.List;
import java.util.Optional;

@RestController
@RequestMapping("/api/tasks")
public class TaskController {

    private final TaskRepository repository;
    private final Counter taskCreatedCounter;
    private final Timer apiResponseTimer;

    public TaskController(TaskRepository repository, MeterRegistry meterRegistry) {
        this.repository = repository;
        this.taskCreatedCounter = Counter.builder("task.created.total")
                .description("Total number of tasks created")
                .register(meterRegistry);
        this.apiResponseTimer = Timer.builder("api.response.time")
                .description("API response time")
                .register(meterRegistry);
    }

    @GetMapping
    public ResponseEntity<List<Task>> list() {
        return apiResponseTimer.record(() -> ResponseEntity.ok(repository.findAll()));
    }

    @GetMapping("/{id}")
    public ResponseEntity<Task> get(@PathVariable Long id) {
        Optional<Task> task = repository.findById(id);
        return task.map(ResponseEntity::ok)
                .orElse(ResponseEntity.notFound().build());
    }

    @PostMapping
    public ResponseEntity<Task> create(@RequestBody Task task) {
        Task saved = apiResponseTimer.record(() -> repository.save(task));
        taskCreatedCounter.increment();
        return ResponseEntity.status(HttpStatus.CREATED).body(saved);
    }

    @PutMapping("/{id}")
    public ResponseEntity<Task> update(@PathVariable Long id, @RequestBody Task task) {
        return apiResponseTimer.record(() -> {
            Optional<Task> existing = repository.findById(id);
            if (existing.isPresent()) {
                Task t = existing.get();
                t.setTitle(task.getTitle());
                t.setDescription(task.getDescription());
                t.setStatus(task.getStatus());
                t.setPriority(task.getPriority());
                return ResponseEntity.ok(repository.save(t));
            }
            return ResponseEntity.notFound().<Task>build();
        });
    }

    @DeleteMapping("/{id}")
    public ResponseEntity<Void> delete(@PathVariable Long id) {
        return apiResponseTimer.record(() -> {
            if (repository.existsById(id)) {
                repository.deleteById(id);
                return ResponseEntity.noContent().<Void>build();
            }
            return ResponseEntity.notFound().<Void>build();
        });
    }
}
