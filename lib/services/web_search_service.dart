import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/ai_search_result.dart';
import '../models/search_query.dart';

class WebSearchService {
  final String _serperApiUrl = 'https://google.serper.dev/search';
  final String _apiKey = '8962845542a19d63056f3765b886a35b915fcdd4';

  Future<List<AiSearchResult>> search(SearchQuery query) async {
    try {
      final response = await http.post(
        Uri.parse(_serperApiUrl),
        headers: {
          'X-API-KEY': _apiKey,
          'Content-Type': 'application/json',
        },
        body: jsonEncode({
          'q': query.rawQuery,
          'gl': 'tz', // Focus results on Tanzania
        }),
      );

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = jsonDecode(response.body);
        final List organic = data['organic'] ?? [];
        
        return organic.take(4).map((r) => AiSearchResult(
          title: r['title'] ?? '',
          description: r['snippet'],
          link: r['link'],
          sourceName: _extractDomain(r['link'] ?? ''),
          source: SearchSource.web,
          imageUrl: r['imageUrl'], // Serper sometimes returns images in organic results
        )).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  String _extractDomain(String url) {
    try {
      return Uri.parse(url).host.replaceFirst('www.', '');
    } catch (_) {
      return 'Web';
    }
  }
}
