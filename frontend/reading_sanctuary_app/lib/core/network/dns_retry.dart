bool isDnsLookupFailure(Object error) =>
    error.toString().toLowerCase().contains('failed host lookup');

Future<T> retryDnsLookup<T>(Future<T> Function() request) async {
  for (var attempt = 0;; attempt++) {
    try {
      return await request();
    } catch (error) {
      if (attempt >= 2 || !isDnsLookupFailure(error)) rethrow;
      await Future<void>.delayed(Duration(seconds: attempt + 1));
    }
  }
}
