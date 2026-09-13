import '../models/business.dart';
import '../models/product.dart';
import '../models/post.dart';

class MockData {
  static final List<Business> businesses = [
    Business(
      id: 'b1',
      name: 'Kawe Sports',
      logoUrl: 'https://images.unsplash.com/photo-1517841905240-472988babdf9?w=200',
      category: 'Sports',
      location: 'Kawe',
      description: 'The home of authentic sportswear in Dar es Salaam.',
      isVerified: true,
      followers: 1240,
    ),
    Business(
      id: 'b2',
      name: 'Mlimani Craft',
      logoUrl: 'https://images.unsplash.com/photo-1441986300917-64674bd600d8?w=200',
      category: 'Crafts',
      location: 'Kinondoni',
      description: 'Handmade local treasures.',
      isVerified: true,
      followers: 850,
    ),
    Business(
      id: 'b3',
      name: 'The Daily Bake',
      logoUrl: 'https://images.unsplash.com/photo-1517433670267-08bbd4be890f?w=200',
      category: 'Food',
      location: 'Masaki',
      description: 'Freshly baked goodness every morning.',
      isVerified: false,
      followers: 3200,
    ),
    Business(
      id: 'b4',
      name: 'Nuru Closet',
      logoUrl: 'https://images.unsplash.com/photo-1534528741775-53994a69daeb?w=200',
      category: 'Fashion',
      location: 'Mbezi',
      description: 'Curated boutique collections.',
      isVerified: true,
      followers: 2100,
    ),
  ];

  static final List<Product> products = [
    Product(
      id: 'p1',
      name: 'Black Football Boots',
      description: 'Match-day boots with a grippy sole and bold street style.',
      price: 100000,
      imageUrl: 'https://images.unsplash.com/photo-1606107557195-0e29a4b5b4aa?w=800',
      category: 'Shoes',
      businessId: 'b1',
      businessName: 'Kawe Sports',
      location: 'Kawe',
    ),
    Product(
      id: 'p2',
      name: 'Handwoven Market Tote',
      description: 'Made locally with durable sisal.',
      price: 45000,
      imageUrl: 'https://images.unsplash.com/photo-1544816155-12df9643f363?w=800',
      category: 'Home & Living',
      businessId: 'b2',
      businessName: 'Mlimani Craft',
      location: 'Kinondoni',
    ),
  ];

  static final List<Post> posts = [
    Post(
      id: 'post1',
      business: businesses[0],
      product: products[0],
      timestamp: '2h ago',
      likes: 1200,
      comments: 48,
    ),
    Post(
      id: 'post2',
      business: businesses[1],
      product: products[1],
      timestamp: 'Yesterday',
      likes: 89,
      comments: 5,
    ),
  ];

  static final List<String> categories = [
    'Fashion',
    'Tech',
    'Food',
    'Nearby',
  ];

  static final Map<String, dynamic> categoryIcons = {
    'Fashion': 0xf028c,
    'Tech': 0xe322,
    'Food': 0xe532,
    'Nearby': 0xe3ab,
  };
}
