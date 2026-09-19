import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import '../core/groq_config.dart';
import '../core/location_hierarchy.dart';
import '../models/post.dart';
import '../models/search_query.dart';
import '../models/ai_search_result.dart';
import '../models/search_result.dart';
import 'web_search_service.dart';

class AiSearchService {
  final _supabase = Supabase.instance.client;
  final _webSearch = WebSearchService();
  Map<String, dynamic>? _lastContext;

  Future<SearchResultSet> search({required String query, Map<String, dynamic>? locationContext}) async {
    try {
      // 1. AI Interprets query to extract structured intent and parameters
      final searchQuery = await _interpretQuery(query, locationContext);
      
      // 2. PRIMARY SOURCE: Search Mova's own Supabase data first
      List<AiSearchResult> movaResults = [];
      if (searchQuery.intent == SearchIntent.productSearch || searchQuery.intent == SearchIntent.businessSearch) {
        movaResults = await _performDeepMovaSearch(searchQuery, locationContext);
      }

      // 3. SECONDARY SOURCE: Advanced Web Search as Fallback/Enrichment
      List<AiSearchResult> webResults = [];
      
      // Heuristic: Search web if Mova results are low, or if intent requires general knowledge/comparison
      bool hasGoodMovaResults = movaResults.any((r) => r.matchType == MatchType.exact || r.matchType == MatchType.close);
      
      bool shouldSearchWeb = !hasGoodMovaResults || 
                            movaResults.length < 2 ||
                            searchQuery.intent == SearchIntent.generalKnowledge || 
                            searchQuery.intent == SearchIntent.comparison;
                            
      if (shouldSearchWeb) {
        webResults = await _webSearch.search(searchQuery);
      }

      // 4. Grounded Summary: AI explains the findings from both sources accurately
      final summary = await _generateSummary(query, movaResults, webResults);

      return SearchResultSet(
        movaResults: movaResults,
        webResults: webResults,
        aiSummary: summary,
      );
    } catch (e) {
      debugPrint('AI Search Orchestration Error: $e');
      return SearchResultSet(
        movaResults: [],
        webResults: [],
        aiSummary: "I encountered an error while searching. Please try again later.",
      );
    }
  }

  /// Implements multi-pass search across Supabase with relevance ranking
  Future<List<AiSearchResult>> _performDeepMovaSearch(SearchQuery query, Map<String, dynamic>? locationContext) async {
    final List<AiSearchResult> allResults = [];
    final Set<String> seenIds = {};
    
    final keywords = (query.keywords ?? query.rawQuery).trim();
    if (keywords.isEmpty) return [];

    try {
      // Pass 1: Exact Title/Category match
      final exactPosts = await _fetchFromSupabase(query, locationContext, matchType: 'exact');
      for (var p in exactPosts) {
        if (seenIds.add(p.product.id)) {
          allResults.add(AiSearchResult.fromPost(p, matchType: MatchType.exact));
        }
      }

      // Pass 2: Close matches (ilike keywords in title)
      if (allResults.length < 5) {
        final closePosts = await _fetchFromSupabase(query, locationContext, matchType: 'close');
        for (var p in closePosts) {
          if (seenIds.add(p.product.id)) {
            allResults.add(AiSearchResult.fromPost(p, matchType: MatchType.close));
          }
        }
      }

      // Pass 3: Related matches (broad keywords in description/category)
      if (allResults.length < 10) {
        final relatedPosts = await _fetchFromSupabase(query, locationContext, matchType: 'related');
        for (var p in relatedPosts) {
          if (seenIds.add(p.product.id)) {
            allResults.add(AiSearchResult.fromPost(p, matchType: MatchType.related));
          }
        }
      }

      return allResults;
    } catch (e) {
      debugPrint('Mova Deep Search Error: $e');
      return [];
    }
  }

  Future<List<Post>> _fetchFromSupabase(SearchQuery query, Map<String, dynamic>? locationContext, {required String matchType}) async {
    final keywords = (query.keywords ?? query.rawQuery).trim();
    var sbQuery = _supabase.from('products').select('*, businesses(*)');
    
    // Visibility constraint
    sbQuery = sbQuery.or('visibility.eq.home_discover,visibility.is.null');

    // Price Filter
    if (query.maxPrice != null && query.maxPrice! > 0) {
      sbQuery = sbQuery.lte('price', query.maxPrice!);
    }
    if (query.minPrice != null && query.minPrice! > 0) {
      sbQuery = sbQuery.gte('price', query.minPrice!);
    }

    // Location Filter
    final searchLocation = query.location ?? locationContext?['area'];
    if (searchLocation != null && searchLocation.isNotEmpty) {
      final filterValues = LocationHierarchy.getFilterValues(searchLocation);
      if (filterValues.isNotEmpty) {
        final orFilter = filterValues.map((v) => 'location.ilike.%$v%').join(',');
        sbQuery = sbQuery.or(orFilter);
      }
    }

    // Category Filter
    if (query.category != null && query.category!.isNotEmpty) {
      sbQuery = sbQuery.ilike('category', '%${query.category}%');
    }

    // Keyword Filter based on match pass
    if (matchType == 'exact') {
      sbQuery = sbQuery.or('title.ilike.$keywords,name.ilike.$keywords');
    } else if (matchType == 'close') {
      sbQuery = sbQuery.or('title.ilike.%$keywords%,name.ilike.%$keywords%');
    } else {
      // Related: search description or brand
      String filter = 'description.ilike.%$keywords%,category.ilike.%$keywords%';
      if (query.brand != null) filter += ',business_name.ilike.%${query.brand}%';
      sbQuery = sbQuery.or(filter);
    }

    final response = await sbQuery.order('created_at', ascending: false).limit(10);
    return (response as List).map((p) => Post.fromMap(p)).toList();
  }

  Future<SearchQuery> _interpretQuery(String query, Map<String, dynamic>? locationContext) async {
    final response = await http.post(
      Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer ${GroqConfig.apiKey}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': GroqConfig.model,
        'messages': [
          {
            'role': 'system',
            'content': '''You are a shopping assistant for Mova marketplace in Tanzania.
            Extract intent and parameters into JSON.
            Valid intents: "product_search", "business_search", "general_knowledge", "comparison".
            
            EXTRACT:
            - category: product type (e.g. "Smartphone", "Sneakers")
            - max_price: numeric (convert "500k" to 500000)
            - min_price: numeric
            - brand: requested brand if any
            - color: requested color
            - location: specific area if mentioned (e.g. "Kawe", "Mbezi")
            - query: optimized keywords for database search (singular, no fluff)
            
            JSON ONLY:
            {
              "intent": string,
              "category": string|null,
              "brand": string|null,
              "color": string|null,
              "min_price": number|null,
              "max_price": number|null,
              "location": string|null,
              "query": string
            }'''
          },
          {
            'role': 'user',
            'content': query,
          }
        ],
        'temperature': 0,
        'response_format': {'type': 'json_object'},
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final json = jsonDecode(data['choices'][0]['message']['content']);
      _lastContext = json;
      return SearchQuery.fromJson(json, query);
    }
    throw Exception('Query interpretation failed');
  }

  Future<String> _generateSummary(String originalQuery, List<AiSearchResult> mova, List<AiSearchResult> web) async {
    if (mova.isEmpty && web.isEmpty) {
      return "I couldn't find any matching products on Mova or the web for \"$originalQuery\". Try different keywords or check our Discover section.";
    }

    final context = {
      "mova_results": mova.map((r) => {
        "title": r.title, 
        "price": r.price, 
        "business": r.sourceName,
        "location": r.location,
        "match": r.matchType.name
      }).toList(),
      "web_info": web.map((r) => {"title": r.title, "source": r.sourceName}).toList(),
    };

    final response = await http.post(
      Uri.parse('https://api.groq.com/openai/v1/chat/completions'),
      headers: {
        'Authorization': 'Bearer ${GroqConfig.apiKey}',
        'Content-Type': 'application/json',
      },
      body: jsonEncode({
        'model': GroqConfig.model,
        'messages': [
          {
            'role': 'system',
            'content': '''You are Mova Shopping Assistant. 
            Grounded in REAL results from Mova marketplace and secondary web info.
            
            STRICT RULES:
            1. PRIORITIZE Mova products. If they exist, describe them as "available on Mova".
            2. Distinguish between Exact, Close, and Related matches.
            3. NEVER invent products or businesses. If Mova results are empty, say so.
            4. Web results are "external recommendations" or "additional findings".
            5. Be helpful but concise.
            
            Query: "$originalQuery"'''
          },
          {
            'role': 'user',
            'content': 'Data: ${jsonEncode(context)}',
          }
        ],
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['choices'][0]['message']['content'];
    }
    return "I found some results for you. Check the Mova listings and external findings below.";
  }
}
