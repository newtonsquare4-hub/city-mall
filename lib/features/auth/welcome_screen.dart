import 'package:flutter/material.dart';
import '../../core/app_theme.dart';
import 'login_screen.dart';
import 'signup_screen.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  // Background image - Sunset city by the sea
  static const String _backgroundImage =
      'https://images.unsplash.com/photo-1514924013411-cbf25faa35bb?w=1200&q=80&auto=format&fit=crop';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // 1. Background Image
          Image.network(
            _backgroundImage,
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),

          // 2. Dark Overlay Gradients
          // Top subtle gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: 0.6),
                  Colors.transparent,
                ],
              ),
            ),
          ),
          // Bottom heavy gradient
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  Colors.black.withValues(alpha: 0.8),
                  Colors.black,
                ],
                stops: const [0.5, 0.85, 1.0],
              ),
            ),
          ),

          // 3. Floating Product Cards (Simulated)
          Positioned(
            right: 40,
            top: 260,
            child: _buildFloatingCard(
              'https://images.unsplash.com/photo-1542291026-7eec264c27ff?w=400&q=80', // Shoes
              angle: -0.1,
              size: 100,
            ),
          ),
          Positioned(
            right: 20,
            top: 380,
            child: _buildFloatingCard(
              'https://images.unsplash.com/photo-1509042239860-f550ce710b93?w=400&q=80', // Coffee
              angle: 0.1,
              size: 90,
            ),
          ),
          Positioned(
            right: 80,
            bottom: 360,
            child: _buildFloatingCard(
              'https://images.unsplash.com/photo-1521572163474-6864f9cf17ab?w=400&q=80', // Shirt
              angle: -0.05,
              size: 95,
            ),
          ),
           Positioned(
            right: 10,
            bottom: 240,
            child: _buildFloatingCard(
              'https://images.unsplash.com/photo-1534723452862-4c874018d66d?w=400&q=80', // Storefront
              angle: 0.05,
              size: 110,
            ),
          ),

          // 4. Main Content
          SafeArea(
            child: Column(
              children: [
                const SizedBox(height: 40),
                // Logo Section
                _buildLogo(),
                const SizedBox(height: 12),
                // Tagline
                const Text(
                  'Shop  •  Discover  •  Connect',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                  ),
                ),
                const SizedBox(height: 16),
                // Subtitle
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 40),
                  child: Text(
                    'Your local marketplace & social community\nin one place.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      height: 1.4,
                    ),
                  ),
                ),
                const Spacer(),
                // Feature Icons
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _buildFeatureIcon(Icons.shopping_bag_outlined, 'Shop Local', 'Support real\nbusinesses'),
                      _buildFeatureIcon(Icons.group_outlined, 'Discover', 'Explore amazing\nproducts & services'),
                      _buildFeatureIcon(Icons.location_on_outlined, 'Connect', 'Meet people &\nlocal businesses'),
                      _buildFeatureIcon(Icons.star_outline_rounded, 'Grow Together', 'Build a stronger\ncommunity'),
                    ],
                  ),
                ),
                const SizedBox(height: 32),
                // Get Started Button
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: ElevatedButton(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const SignupScreen()),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.movaYellow,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(100)),
                        elevation: 0,
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Get Started',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded, size: 20),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                // Sign In Link
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'Already have an account? ',
                      style: TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen()),
                      ),
                      child: const Text(
                        'Sign In',
                        style: TextStyle(
                          color: AppTheme.movaYellow,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLogo() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        const Text(
          'm',
          style: TextStyle(
            color: Colors.white,
            fontSize: 72,
            fontWeight: FontWeight.w900,
            letterSpacing: -4,
          ),
        ),
        Stack(
          alignment: Alignment.center,
          children: [
            const Text(
              'o',
              style: TextStyle(
                color: Colors.white,
                fontSize: 72,
                fontWeight: FontWeight.w900,
                letterSpacing: -4,
              ),
            ),
            Transform.translate(
              offset: const Offset(0, 4),
              child: const Icon(
                Icons.location_on,
                color: AppTheme.movaYellow,
                size: 28,
              ),
            ),
          ],
        ),
        const Text(
          'va',
          style: TextStyle(
            color: Colors.white,
            fontSize: 72,
            fontWeight: FontWeight.w900,
            letterSpacing: -4,
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingCard(String imageUrl, {required double angle, required double size}) {
    return Transform.rotate(
      angle: angle,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 2),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.3),
              blurRadius: 10,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.network(
            imageUrl,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }

  Widget _buildFeatureIcon(IconData icon, String title, String subtitle) {
    return Column(
      children: [
        Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.1),
            shape: BoxShape.circle,
          ),
          child: Icon(icon, color: Colors.white, size: 28),
        ),
        const SizedBox(height: 12),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          subtitle,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.7),
            fontSize: 9,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}
