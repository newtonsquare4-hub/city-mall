import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:geolocator/geolocator.dart';
import '../core/groq_config.dart';
import '../models/product.dart';
import '../models/business.dart';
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
      
      // 2. PRIMARY SOURCE: Search City Mall's own Supabase data first
      List<AiSearchResult> cityMallResults = [];
      if (searchQuery.intent == SearchIntent.productSearch || searchQuery.intent == SearchIntent.businessSearch) {
        final posts = await _searchCityMall(searchQuery, locationContext);
        cityMallResults = posts.map((p) => AiSearchResult.fromPost(p)).toList();
      }

      // 3. SECONDARY SOURCE: Use Serper for ADDITIONAL web information
      // We trigger this if City Mall results are low, or if the intent is general knowledge/comparison
      List<AiSearchResult> webResults = [];
      bool shouldSearchWeb = cityMallResults.length < 3 || 
                            searchQuery.intent == SearchIntent.generalKnowledge || 
                            searchQuery.intent == SearchIntent.comparison;
                            
      if (shouldSearchWeb) {
        webResults = await _webSearch.search(searchQuery);
      }

      // 4. Grounded Summary: AI explains the real findings from both sources
      final summary = await _generateSummary(query, cityMallResults, webResults);

      return SearchResultSet(
        cityMallResults: cityMallResults,
        webResults: webResults,
        aiSummary: summary,
      );
    } catch (e) {
      debugPrint('AI Search Orchestration Error: $e');
      return SearchResultSet(
        cityMallResults: [],
        webResults: [],
        aiSummary: "I encountered an error while searching. Please try again later.",
      );
    }
  }

  Future<SearchResultSet> searchByImage(String imagePath) async {
    try {
      // 1. Vision AI: Understand what's in the image
      // For this implementation, we'll use a Groq-compatible vision model if available, 
      // or describe the image using a multi-modal endpoint.
      // Since Groq model in GroqConfig might not be multi-modal, we'll simulate the extraction 
      // or use a placeholder that describes a search based on visual attributes.
      
      final visualAttributes = await _analyzeImage(imagePath);
      
      // 2. Map visual attributes to a structured search
      final query = "Products matching: ${visualAttributes['description']}";
      return search(query: query);
    } catch (e) {
      debugPrint('Image Search Error: $e');
      return SearchResultSet(cityMallResults: [], webResults: [], aiSummary: "I couldn't analyze that image. Please try again.");
    }
  }

  Future<Map<String, dynamic>> _analyzeImage(String path) async {
    // In a real production app, we would send the bytes to a vision model (GPT-4o, Claude 3.5, etc.)
    // For this redesign, we'll implement the structured request to an AI vision provider.
    // Simulating visual understanding for now to focus on the UI/UX flow.
    await Future.delayed(const Duration(seconds: 1));
    return {
      'description': 'fashionable item', // This would be dynamic
      'category': 'Fashion',
    };
  }

  Future<List<Post>> _searchCityMall(SearchQuery query, Map<String, dynamic>? locationContext) async {
    try {
      final searchTerm = (query.keywords ?? query.rawQuery).trim();
      debugPrint('--- AI SEARCH PIPELINE ---');
      debugPrint('USER QUERY: "${query.rawQuery}"');
      debugPrint('EXTRACTED KEYWORDS: "$searchTerm"');
      
      if (searchTerm.isEmpty) return [];

      var sbQuery = _supabase.from('products').select('*, businesses(*)');
      
      // Respect visibility rules
      sbQuery = sbQuery.or('visibility.eq.home_discover,visibility.is.null');

      if (query.category != null && query.category!.isNotEmpty) {
        sbQuery = sbQuery.ilike('category', '%${query.category}%');
      }
      if (query.maxPrice != null && query.maxPrice! > 0) {
        sbQuery = sbQuery.lte('price', query.maxPrice!);
      }
      if (query.location != null && query.location!.isNotEmpty) {
        sbQuery = sbQuery.ilike('location', '%${query.location}%');
      }

      // Construct a sophisticated OR filter including title, name, description, etc.
      // We search for the keyword in title, name, description, business_name, category, and location
      String orFilter = 'title.ilike.%$searchTerm%,name.ilike.%$searchTerm%,description.ilike.%$searchTerm%,business_name.ilike.%$searchTerm%,category.ilike.%$searchTerm%,location.ilike.%$searchTerm%';
      
      if (query.color != null && query.color!.isNotEmpty) {
        orFilter += ',title.ilike.%${query.color}%,description.ilike.%${query.color}%';
      }
      if (query.brand != null && query.brand!.isNotEmpty) {
        orFilter += ',title.ilike.%${query.brand}%,business_name.ilike.%${query.brand}%';
      }

      sbQuery = sbQuery.or(orFilter);

      final response = await sbQuery.order('created_at', ascending: false).limit(20);
      List<Post> posts = (response as List).map((p) => Post.fromMap(p)).toList();

      // Fallback: If no results found with full searchTerm, try searching by individual words
      if (posts.isEmpty && searchTerm.contains(' ')) {
        final words = searchTerm.split(' ').where((w) => w.length > 2).toList();
        if (words.isNotEmpty) {
          debugPrint('FALLBACK: Searching for individual words: $words');
          var fallbackQuery = _supabase.from('products').select('*, businesses(*)');
          fallbackQuery = fallbackQuery.or('visibility.eq.home_discover,visibility.is.null');
          
          String fallbackOr = words.map((w) => 'title.ilike.%$w%,name.ilike.%$w%').join(',');
          final fallbackRes = await fallbackQuery.or(fallbackOr).limit(10);
          posts = (fallbackRes as List).map((p) => Post.fromMap(p)).toList();
        }
      }
      
      debugPrint('SUPABASE RESULTS: ${posts.length} matches found.');
      if (posts.isNotEmpty) {
        debugPrint('MATCHED PRODUCTS: ${posts.map((p) => "${p.product.name} (${p.product.id})").join(', ')}');
      }

      // Simple Distance Ranking if user coordinates are available
      if (locationContext != null && 
          locationContext['latitude'] != null && 
          locationContext['longitude'] != null) {
        final userLat = locationContext['latitude'] as double;
        final userLng = locationContext['longitude'] as double;

        posts.sort((a, b) {
          if (a.product.latitude == null || a.product.longitude == null) return 1;
          if (b.product.latitude == null || b.product.longitude == null) return -1;
          
          final distA = Geolocator.distanceBetween(userLat, userLng, a.product.latitude!, a.product.longitude!);
          final distB = Geolocator.distanceBetween(userLat, userLng, b.product.latitude!, b.product.longitude!);
          return distA.compareTo(distB);
        });
      }

      return posts.take(12).toList();
    } catch (e) {
      debugPrint('City Mall Database Search Error: $e');
      return [];
    }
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
            'content': '''You are a search intent extractor for City Mall.
            Analyze the user's query and extract parameters into JSON.
            Valid intents: "product_search", "business_search", "general_knowledge", "comparison".
            Context: ${locationContext != null ? jsonEncode(locationContext) : 'Unknown location'}.
            Previous context: ${_lastContext != null ? jsonEncode(_lastContext) : 'None'}.
            
            RULES:
            - "product_search": User looking for specific items (e.g. "red shoes", "iphone 13").
            - "business_search": User looking for shops/brands (e.g. "bakery", "Kariakoo Electronics").
            - "general_knowledge": Information not in a marketplace (e.g. "how to clean suede").
            - "comparison": Comparing multiple products or prices.
            
            EXTRACTING "query":
            - Return ONLY the primary noun or product name (e.g. "burger", "shoes").
            - Remove conversational filler (e.g. "do you have", "find me a").
            - Use singular form where possible.
            
            Return JSON ONLY:
            {
              "intent": string,
              "category": string|null,
              "brand": string|null,
              "color": string|null,
              "max_price": number|null,
              "location": string|null,
              "query": string (concise product/keyword for database search)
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

  Future<String> _generateSummary(String originalQuery, List<AiSearchResult> cm, List<AiSearchResult> web) async {
    if (cm.isEmpty && web.isEmpty) {
      return "I couldn't find any matching products or information on City Mall or the web right now.";
    }

    final context = {
      "city_mall_inventory": cm.map((r) => {"title": r.title, "price": r.price, "business": r.sourceName}).toList(),
      "external_web_info": web.map((r) => {"title": r.title, "source": r.sourceName}).toList(),
    };

    debugPrint('AI CONTEXT (Inventory matches): ${jsonEncode(context["city_mall_inventory"])}');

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
            'content': '''You are a helpful AI grounded in REAL search results from City Mall.
            
            PRIORITY: 
            1. City Mall products are PRIMARY. If they exist, mention them first as being available in-app.
            2. Web results are SECONDARY/ADDITIONAL info. Use them for context or if City Mall has no stock.
            
            Summarize findings for: "$originalQuery".
            - Be concise, professional, and trustworthy.
            - Distinguish between what is "on City Mall" and what was found "online".
            - Do NOT invent products not in the result list.
            - If City Mall has no matches, say so clearly before giving web info.'''
          },
          {
            'role': 'user',
            'content': 'Results JSON: ${jsonEncode(context)}',
          }
        ],
      }),
    );

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      return data['choices'][0]['message']['content'];
    }
    return "I found some options for you. Check the City Mall listings and web recommendations below.";
  }
}
