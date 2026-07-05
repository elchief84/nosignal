import '../../domain/entities/operation.dart';
import '../../domain/value_objects/http_response.dart';

sealed class ConflictResolution {
  const ConflictResolution();
}

class RetryResolution extends ConflictResolution {
  final Operation modified;

  const RetryResolution(this.modified);
}

class DiscardResolution extends ConflictResolution {
  const DiscardResolution();
}

abstract class ConflictResolver {
  Future<ConflictResolution> resolve(
    Operation operation,
    HttpResponse response,
  );
}
