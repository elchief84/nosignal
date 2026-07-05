# NoSignal

Offline-first API orchestration framework for Flutter/Dart applications.

NoSignal ensures API operations are never lost and are automatically synchronized with the backend when connectivity is restored.

---

## Installation

```yaml
dependencies:
  nosignal:
    path: /
```

Zero external dependencies. Requires Dart SDK `^3.5.0`.

---

## Quick Start

```dart
import 'package:nosignal/nosignal.dart';

void main() async {
  // 1. Create configuration with real implementations
  final config = NoSignalConfig(
    repository: MyPersistentOperationRepository(),
    connectivity: DefaultMonitor(),
    httpClient: DefaultHttpClient(),
    retryPolicy: const RetryPolicy(
      maxAttempts: 3,
      baseDelay: Duration(seconds: 1),
      strategy: BackoffStrategy.exponential,
    ),
    cacheRepository: InMemoryResponseCache(),
  );

  // 2. Create and initialize
  final nosignal = NoSignalImpl(config: config);
  await nosignal.initialize();

  // 3. Execute operations
  final result = await nosignal.execute(
    const OperationRequest(
      scope: UserScope('user-123'),
      method: HttpMethod.post,
      endpoint: Endpoint(path: 'https://api.example.com/users'),
      headers: {'Content-Type': 'application/json'},
      body: utf8.encode('{"name":"Alice"}'),
    ),
  );

  // 4. Handle the result
  switch (result) {
    case OperationSuccess(:final response):
      print('Success: ${response.statusCode}');
    case OperationFailure(:final failure):
      print('Failed: $failure');
  }

  // 5. Observe operation state
  nosignal.observe().listen((event) {
    print('Event: $event');
  });

  // 6. Cleanup
  await nosignal.dispose();
}
```

---

## Core Concepts

### Operation Lifecycle

```
pending ──→ syncing ──→ confirmed
   │           │
   │           ├──→ failed (retryable) ──→ pending (retry)
   │           │
   │           ├──→ failed (terminal)
   │           │
   │           └──→ conflict ──→ pending (resolved) or failed
   │
   └──→ cancelled
```

### Online Flow

1. `nosignal.execute(request)` — request is sent immediately
2. The Future resolves with `OperationSuccess(response)` when the server responds
3. Response is optionally cached (for GET requests)

### Offline Flow

1. `nosignal.execute(request)` — operation is persisted to the store
2. The Future remains pending
3. When connectivity returns, the `SyncEngine` processes all pending operations in FIFO order
4. The Future resolves with the result

---

## API Reference

### `NoSignal`

The public facade — single entry point.

| Method | Description |
|--------|-------------|
| `Future<OperationResult> execute(OperationRequest request)` | Executes an operation (read or write). Returns the result when the operation reaches a terminal state. |
| `Future<void> cancel(OperationId id)` | Cancels a pending operation. |
| `Stream<OperationEvent> observe({OperationId? id})` | Stream of events, optionally filtered by operationId. |
| `Future<void> clearScope(UserScope scope)` | Removes all operations for a scope (e.g., logout). |
| `Future<void> dispose()` | Stops the sync engine and releases resources. |

### `NoSignalConfig`

Immutable configuration for the facade.

| Parameter | Type | Required | Description |
|-----------|------|:---:|-------------|
| `repository` | `OperationRepository` | ✓ | Operation persistence |
| `connectivity` | `ConnectivityRepository` | ✓ | Connectivity monitoring |
| `httpClient` | `HttpClient` | ✓ | HTTP client for requests |
| `retryPolicy` | `RetryPolicy` | ✓ | Retry policy |
| `conflictResolver` | `ConflictResolver?` | | 409 conflict resolution |
| `cacheRepository` | `CacheRepository?` | | Cache for GET responses |
| `isolateController` | `IsolateController?` | | Background isolate controller |

### `OperationResult`

```dart
sealed class OperationResult {
  const OperationResult();
}

class OperationSuccess extends OperationResult {
  final OperationId operationId;
  final HttpResponse response;
}

class OperationFailure extends OperationResult {
  final OperationId operationId;
  final Failure failure;
}
```

### `OperationRequest`

```dart
class OperationRequest {
  final UserScope scope;
  final HttpMethod method;
  final Endpoint endpoint;
  final Map<String, String> headers;
  final List<int>? body;
}
```

### `RetryPolicy`

```dart
const RetryPolicy({
  required int maxAttempts,
  required Duration baseDelay,
  BackoffStrategy strategy = BackoffStrategy.exponential,
  Set<int> retryableStatusCodes = {408, 429, 500, 502, 503, 504},
});

// Presets:
RetryPolicy.none  // maxAttempts: 1, baseDelay: Duration.zero
```

Backoff strategies:
- `BackoffStrategy.fixed` — same delay on every attempt
- `BackoffStrategy.linear` — delay × n
- `BackoffStrategy.exponential` — delay × 2^(n-1)

### `ConflictResolver`

```dart
abstract class ConflictResolver {
  Future<ConflictResolution> resolve(Operation operation, HttpResponse response);
}

// Possible resolutions:
RetryResolution(Operation modified)  // Retry with modified operation
DiscardResolution()                  // Accept the failure
```

### Domain Events

```dart
OperationCreated(OperationId)
OperationStateChanged(OperationId, OperationState? previous, OperationState new)
OperationCompleted(OperationId, HttpResponse)
OperationFailed(OperationId, Failure)
SyncStarted(UserScope)
SyncCompleted(UserScope)
```

### Failures

```dart
NetworkUnavailable()
OperationNotFound(OperationId)
OperationAlreadyExists(OperationId)
MaxRetriesExceeded(OperationId, {HttpResponse? lastResponse})
ConflictUnresolved(OperationId, HttpResponse)
ServerError(OperationId, int statusCode, HttpResponse)
SerializationError(String message)
IsolateUnavailable()
ScopeCleared(UserScope)
```

### Value Objects

| Class | Description |
|--------|-------------|
| `OperationId` | Client-generated unique identifier |
| `IdempotencyKey` | Derived from OperationId, sent as `X-Idempotency-Key` header |
| `UserScope` | User/session context |
| `HttpMethod` | Enum: `get`, `post`, `put`, `patch`, `delete` |
| `Endpoint` | URL path + query parameters |
| `HttpRequest` | Method, endpoint, headers, body |
| `HttpResponse` | Status code, headers, body |
| `Timestamp` | Wraps `DateTime` |
| `AttemptCount` | Non-negative attempt counter |
| `SequenceNumber` | Monotonic counter for FIFO ordering |

---

## Provided Implementations

### Data Layer

| Class | Description |
|--------|-------------|
| `DefaultHttpClient` | Real HTTP client via `dart:io` |
| `DefaultMonitor` | Connectivity monitoring via `InternetAddress.lookup` |
| `InMemoryOperationStore` | In-memory store for testing |
| `InMemoryResponseCache` | In-memory cache for testing |
| `FakeHttpClient` | Controllable HTTP client for tests |
| `FakeConnectivityMonitor` | Controllable connectivity monitor for tests |
| `OperationMapper` | `Operation` ↔ JSON serialization |

### Consumer Interfaces

These interfaces must be implemented by the consumer for production use:

```dart
abstract class OperationRepository {
  Future<void> save(Operation operation);
  Future<Operation?> findById(OperationId id);
  Future<List<Operation>> pending(UserScope scope);
  Future<void> update(Operation operation);
  Future<void> deleteByScope(UserScope scope);
}

abstract class HttpClient {
  Future<HttpResponse> send(HttpRequest request);
}

abstract class ConnectivityRepository {
  Stream<ConnectivityStatus> get statusChanges;
  Future<bool> get isConnected;
}

abstract class CacheRepository {
  Future<void> store(HttpRequest request, HttpResponse response);
  Future<HttpResponse?> lookup(HttpRequest request);
  Future<void> invalidate(HttpRequest request);
  Future<void> clear();
}

abstract class ConflictResolver {
  Future<ConflictResolution> resolve(Operation operation, HttpResponse response);
}
```

---

## Testing

The library is built with TDD. To run the tests:

```bash
flutter test test/
```

**191 tests** across:

| Layer | Tests |
|-------|-----:|
| Domain (value objects, entities, state) | 87 |
| Application (use cases, sync engine, isolate, facade) | 72 |
| Data (store, cache, http, connectivity, mappers) | 32 |

All components are testable in isolation using the provided fake implementations.

### Test Setup Example

```dart
final repo = InMemoryOperationStore();
final connectivity = FakeConnectivityMonitor(initialStatus: ConnectivityStatus.online);
final httpClient = FakeHttpClient();
final cache = InMemoryResponseCache();

httpClient.setResponse(request, const HttpResponse(statusCode: 200));

final config = NoSignalConfig(
  repository: repo,
  connectivity: connectivity,
  httpClient: httpClient,
  retryPolicy: const RetryPolicy(maxAttempts: 3, baseDelay: Duration.zero),
  cacheRepository: cache,
);

final nosignal = NoSignalImpl(config: config);
await nosignal.initialize();
```

---

## Architecture

```
nosignal/
├── domain/           # Pure business logic (zero dependencies, zero Flutter)
│   ├── entities/     # Operation, OperationQueue
│   ├── value_objects/# OperationId, HttpMethod, Endpoint, ...
│   ├── state/        # OperationState (enum + transitions)
│   ├── events/       # OperationEvent (sealed class hierarchy)
│   ├── failures/     # Failure (sealed class hierarchy)
│   └── repositories/ # Interfaces (OperationRepository, ConnectivityRepository, CacheRepository)
│
├── application/      # Orchestration (depends only on domain)
│   ├── use_cases/    # ExecuteOperation, CancelOperation, ObserveOperation, ClearScope, SyncQueue
│   ├── sync/         # SyncEngine, RetryPolicy, ConflictResolver
│   ├── isolate/      # IsolateController + messages
│   └── facade/       # NoSignal (public API entry point)
│
└── data/             # Concrete implementations (implements domain contracts)
    ├── http/         # HttpClient + DefaultHttpClient (dart:io) + FakeHttpClient
    ├── storage/      # OperationStore + InMemoryOperationStore
    ├── connectivity/ # ConnectivityMonitor + DefaultMonitor + FakeConnectivityMonitor
    ├── cache/        # ResponseCache + InMemoryResponseCache
    └── mappers/      # OperationMapper (JSON serialization)
```

---

## Design Decisions

| Decision | Choice | Rationale |
|----------|--------|-----------|
| Operation scope | Full request/response (read + write) | Reads benefit from caching; writes benefit from queuing |
| Replay ordering | Strict global order (SequenceNumber) | Preserves causality |
| Idempotency | Client-generated ID | Framework controls uniqueness; sent as `X-Idempotency-Key` header |
| Conflict resolution | Consumer-defined resolver | Framework cannot know domain-specific merge strategies |
| Retry policy | Configurable | Different APIs require different strategies |
| Result delivery | Future + Stream | Future for immediate result; Stream for state transitions |
| User context | Queue scoped per UserScope | Supports logout/account switch |
| Dependencies | Zero external | Dart SDK + Flutter SDK only |

---

## Edge Cases

- **Duplicate operations**: `OperationAlreadyExists` if same `OperationId` is submitted twice
- **Retry exhausted**: `MaxRetriesExceeded` with last response, operation marked `failed`
- **Partial failure**: operation N fails but N+1 still gets processed
- **Unresolved conflict**: `ConflictUnresolved` if resolver throws or returns `discard()`
- **App termination mid-sync**: operations persisted before transitions (write-ahead); on restart, operations in `syncing` are reset to `pending`
- **Isolate crash**: main isolate detects isolate death and can restart it
- **Logout during sync**: `clearScope()` stops processing and deletes pending operations
- **GET offline**: cache lookup; cache miss → `NetworkUnavailable`

---

## Usage Patterns

### POST with conflict resolution

```dart
class MyConflictResolver extends ConflictResolver {
  @override
  Future<ConflictResolution> resolve(Operation op, HttpResponse res) async {
    final modified = op.copyWith(
      request: op.request.copyWith(/* updated data */),
    );
    return RetryResolution(modified);
  }
}

final config = NoSignalConfig(
  // ...
  conflictResolver: MyConflictResolver(),
);
```

### Observing operation state

```dart
final result = await nosignal.execute(request);

// Or watch in real-time
nosignal.observe(id: result.operationId).listen((event) {
  if (event is OperationCompleted) {
    print('Completed!');
  } else if (event is OperationFailed) {
    print('Failed: ${event.failure}');
  }
});
```

### Background isolate

```dart
final config = NoSignalConfig(
  // ...
  isolateController: IsolateControllerImpl(),
);
final nosignal = NoSignalImpl(config: config);
await nosignal.initialize();
// Sync engine now processes operations in a separate isolate
```

### GET with cache

```dart
final config = NoSignalConfig(
  // ...
  cacheRepository: InMemoryResponseCache(),
);

final result = await nosignal.execute(
  const OperationRequest(
    scope: UserScope('user-1'),
    method: HttpMethod.get,
    endpoint: Endpoint(path: 'https://api.example.com/users'),
  ),
);

// Online: request sent, response cached
// Offline: response served from cache
```

---

## Clean Architecture

- **Domain**: Pure Dart, zero dependencies, zero Flutter imports
- **Application**: depends only on Domain
- **Data**: implements Domain contracts
- **Public API**: single `NoSignal` facade — stable and minimal

The library contains no widgets, no UI logic, and no presentation framework dependencies.
