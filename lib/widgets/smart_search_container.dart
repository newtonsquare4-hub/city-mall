import 'package:flutter/material.dart';
import '../core/app_theme.dart';

class SmartSearchContainer extends StatefulWidget {
  final Function(String) onSearch;
  final VoidCallback onImageUpload;

  const SmartSearchContainer({
    super.key,
    required this.onSearch,
    required this.onImageUpload,
  });

  @override
  State<SmartSearchContainer> createState() => _SmartSearchContainerState();
}

class _SmartSearchContainerState extends State<SmartSearchContainer> {
  final TextEditingController _controller = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white,
            const Color(0xFFFDFBF9).withOpacity(0.5),
          ],
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Colors.grey.shade100, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 30,
            offset: const Offset(0, 15),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppTheme.peach.withOpacity(0.15),
                  shape: BoxShape.circle,
                ),
                child: const Text('✨', style: TextStyle(fontSize: 14)),
              ),
              const SizedBox(width: 10),
              Text(
                'AI Smart Search',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  color: Colors.grey.shade600,
                  letterSpacing: 0.5,
                  textBaseline: TextBaseline.alphabetic,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            "What can we find for you?",
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              color: AppTheme.textPrimary,
              height: 1.1,
              letterSpacing: -0.8,
            ),
          ),
          const SizedBox(height: 24),
          TextField(
            controller: _controller,
            onSubmitted: (value) => widget.onSearch(value),
            decoration: InputDecoration(
              hintText: 'Try "Red Nike sneakers" or "Burgers near me"',
              hintStyle: TextStyle(color: Colors.grey.shade400, fontSize: 14, fontWeight: FontWeight.w500),
              prefixIcon: const Icon(Icons.search_rounded, color: AppTheme.primary, size: 22),
              fillColor: const Color(0xFFF8F9FA),
              filled: true,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 18),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: GestureDetector(
                  onTap: widget.onImageUpload,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.camera_alt_rounded, size: 18, color: Colors.black87),
                        const SizedBox(width: 8),
                        const Text(
                          'Scan Image',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Colors.black87),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: ElevatedButton(
                  onPressed: () => widget.onSearch(_controller.text),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 8,
                    shadowColor: AppTheme.primary.withOpacity(0.3),
                  ),
                  child: const Text('Ask City AI', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
