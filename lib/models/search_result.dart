import 'ai_search_result.dart';

class SearchResultSet {
  final List<AiSearchResult> cityMallResults;
  final List<AiSearchResult> webResults;
  final String aiSummary;
  final List<String> relatedQueries;

  SearchResultSet({
    required this.cityMallResults,
    required this.webResults,
    required this.aiSummary,
    this.relatedQueries = const [],
  });

  bool get isEmpty => cityMallResults.isEmpty && webResults.isEmpty;
}
