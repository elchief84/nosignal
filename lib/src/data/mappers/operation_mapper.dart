import 'dart:convert';

import '../../domain/entities/operation.dart';
import '../../domain/value_objects/operation_id.dart';
import '../../domain/value_objects/user_scope.dart';
import '../../domain/value_objects/http_method.dart';
import '../../domain/value_objects/endpoint.dart';
import '../../domain/value_objects/http_request.dart';
import '../../domain/value_objects/http_response.dart';
import '../../domain/value_objects/idempotency_key.dart';
import '../../domain/value_objects/timestamp.dart';
import '../../domain/value_objects/attempt_count.dart';
import '../../domain/value_objects/sequence_number.dart';
import '../../domain/state/operation_state.dart';
import '../../domain/failures/failure.dart';

class OperationMapper {
  Map<String, dynamic> toMap(Operation operation) {
    return {
      'id': operation.id.value,
      'scope': operation.scope.value,
      'method': operation.request.method.name,
      'path': operation.request.endpoint.path,
      'queryParameters': operation.request.endpoint.queryParameters,
      'headers': operation.request.headers,
      'body': operation.request.body != null
          ? base64Encode(operation.request.body!)
          : null,
      'state': operation.state.name,
      'createdAt': operation.createdAt.value.toIso8601String(),
      'sequence': operation.sequence.value,
      'attempts': operation.attempts.value,
      'lastAttemptAt': operation.lastAttemptAt?.value.toIso8601String(),
      'lastResponseStatusCode': operation.lastResponse?.statusCode,
      'lastResponseHeaders': operation.lastResponse?.headers,
      'lastResponseBody': operation.lastResponse?.body != null
          ? base64Encode(operation.lastResponse!.body!)
          : null,
      'idempotencyKey': operation.idempotencyKey.value,
    };
  }

  Operation? fromMap(Map<String, dynamic> map) {
    try {
      return Operation(
        id: OperationId(map['id'] as String),
        scope: UserScope(map['scope'] as String),
        request: HttpRequest(
          method: HttpMethod.values.firstWhere(
            (m) => m.name == map['method'],
          ),
          endpoint: Endpoint(
            path: map['path'] as String,
            queryParameters:
                Map<String, String>.from(map['queryParameters'] as Map? ?? {}),
          ),
          headers: Map<String, String>.from(map['headers'] as Map? ?? {}),
          body: map['body'] != null
              ? base64Decode(map['body'] as String)
              : null,
        ),
        state: OperationState.values.firstWhere(
          (s) => s.name == map['state'],
        ),
        createdAt: Timestamp(DateTime.parse(map['createdAt'] as String)),
        sequence: SequenceNumber(map['sequence'] as int),
        attempts: AttemptCount(map['attempts'] as int),
        lastAttemptAt: map['lastAttemptAt'] != null
            ? Timestamp(DateTime.parse(map['lastAttemptAt'] as String))
            : null,
        lastResponse: map['lastResponseStatusCode'] != null
            ? HttpResponse(
                statusCode: map['lastResponseStatusCode'] as int,
                headers:
                    Map<String, String>.from(map['lastResponseHeaders'] as Map? ?? {}),
                body: map['lastResponseBody'] != null
                    ? base64Decode(map['lastResponseBody'] as String)
                    : null,
              )
            : null,
        idempotencyKey: IdempotencyKey(map['idempotencyKey'] as String),
      );
    } catch (e) {
      throw SerializationError(e.toString());
    }
  }

  String toJson(Operation operation) => jsonEncode(toMap(operation));

  Operation? fromJson(String json) {
    try {
      return fromMap(jsonDecode(json) as Map<String, dynamic>);
    } catch (e) {
      throw SerializationError(e.toString());
    }
  }
}
