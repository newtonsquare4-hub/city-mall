import 'ai_search_result.dart';

class SearchResultSet {
  final List<AiSearchResult> movaResults;
  final List<AiSearchResult> webResults;
  final String aiSummary;
  final List<String> relatedQueries;

  SearchResultSet({
    required this.movaResults,
    required this.webResults,
    required this.aiSummary,
    this.relatedQueries = const [],
  });

  bool get isEmpty => movaResults.isEmpty && webResults.isEmpty;
}
