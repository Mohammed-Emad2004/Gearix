Never _unsupported() =>
    throw UnsupportedError('Hosted checkout requires Flutter Web.');
String? read(String key) => _unsupported();
void write(String key, String value) => _unsupported();
void open(String url) => _unsupported();
