sealed class ApiException implements Exception {
  const ApiException(this.message);

  final String message;

  @override
  String toString() => message;
}

final class ApiNetworkException extends ApiException {
  const ApiNetworkException(super.message);
}

final class ApiTimeoutException extends ApiException {
  const ApiTimeoutException(super.message);
}

final class ApiHttpException extends ApiException {
  const ApiHttpException({
    required this.statusCode,
    required String message,
    this.code,
  }) : super(message);

  final int statusCode;
  final String? code;
}

final class ApiContractException extends ApiException {
  const ApiContractException(super.message);
}
