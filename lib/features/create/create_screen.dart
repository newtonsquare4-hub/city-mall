import 'dart:io';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:video_player/video_player.dart';
import 'package:flutter/foundation.dart';
import '../../core/geoapify_config.dart';
import '../../core/app_theme.dart';
import '../../core/responsive.dart';
import '../../models/product.dart';
import '../../models/business.dart';
import '../../models/business_location.dart';
import '../../services/business_location_service.dart';
import '../main_navigation.dart';

class CreateScreen extends StatefulWidget {
  final Product? editProduct;
  const CreateScreen({super.key, this.editProduct});

  @override
  State<CreateScreen> createState() => _CreateScreenState();
}

class _CreateScreenState extends State<CreateScreen> {
  final _supabase = Supabase.instance.client;
  final _locationService = BusinessLocationService();
  final _picker = ImagePicker();
  final PageController _pageController = PageController();

  int _currentStep = 0;
  bool _isPublishing = false;
  bool _isLoadingInitial = true;

  // Data
  List<XFile> _selectedMedia = [];
  XFile? _selectedVideo;
  VideoPlayerController? _videoPreviewController;
  bool _isVideoInitialized = false;
  double _uploadProgress = 0;
  final _nameController = TextEditingController();
  final _priceController = TextEditingController();
  final _descriptionController = TextEditingController();
  String _category = 'Fashion';
  
  Business? _selectedBusiness;
  List<Business> _userBusinesses = [];
  
  BusinessLocation? _selectedLocation;
  List<BusinessLocation> _savedLocations = [];

  @override
  void initState() {
    super.initState();
    _initData();
  }

  Future<void> _initData() async {
    await _loadUserBusinesses();
    if (widget.editProduct != null) {
      _nameController.text = widget.editProduct!.name;
      _priceController.text = widget.editProduct!.price.toInt().toString();
      _descriptionController.text = widget.editProduct!.description;
      _category = widget.editProduct!.category;
    }
    if (mounted) setState(() => _isLoadingInitial = false);
  }

  Future<void> _loadUserBusinesses() async {
    try {
      final user = _supabase.auth.currentUser;
      if (user == null) return;

      final response = await _supabase.from('businesses').select('*').eq('user_id', user.id);
      _userBusinesses = (response as List).map((b) => Business.fromMap(b)).toList();
      
      if (_userBusinesses.isNotEmpty) {
        _selectedBusiness = _userBusinesses.first;
        await _loadBusinessLocations(_selectedBusiness!.id);
      }
    } catch (e) {
      debugPrint('Error loading businesses: $e');
    }
  }

  Future<void> _loadBusinessLocations(String businessId) async {
    _savedLocations = await _locationService.getBusinessLocations(businessId);
    if (_savedLocations.isNotEmpty) {
      _selectedLocation = _savedLocations.firstWhere(
        (l) => l.isDefault, 
        orElse: () => _savedLocations.first
      );
    } else {
      _selectedLocation = null;
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    _nameController.dispose();
    _priceController.dispose();
    _descriptionController.dispose();
    _videoPreviewController?.dispose();
    super.dispose();
  }

  // --- ACTIONS ---

  Future<void> _pickMedia() async {
    if (Responsive.isDesktop(context)) {
      _showDesktopMediaChoice();
    } else {
      _showMediaChoice();
    }
  }

  void _showMediaChoice() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              const Text('Add Media', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: _mediaChoiceTile(Icons.photo_rounded, 'Photo', 'Images', () { Navigator.pop(ctx); _pickImage(); })),
                const SizedBox(width: 12),
                Expanded(child: _mediaChoiceTile(Icons.videocam_rounded, 'Video', 'MP4, MOV', () { Navigator.pop(ctx); _pickVideo(); })),
              ]),
              const SizedBox(height: 12),
              Text('Choose one photo set or a single video. Real uploads only.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
            ],
          ),
        ),
      ),
    );
  }

  void _showDesktopMediaChoice() {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Add Media', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: _mediaChoiceTile(Icons.photo_rounded, 'Photo', 'Images', () { Navigator.pop(ctx); _pickImage(); })),
                  const SizedBox(width: 12),
                  Expanded(child: _mediaChoiceTile(Icons.videocam_rounded, 'Video', 'MP4, MOV', () { Navigator.pop(ctx); _pickVideo(); })),
                ]),
                const SizedBox(height: 16),
                Text('Images and videos are uploaded to Supabase Storage. No demo files.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12), textAlign: TextAlign.center),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _mediaChoiceTile(IconData icon, String title, String subtitle, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade200), borderRadius: BorderRadius.circular(16)),
        child: Column(children: [
          Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppTheme.primary.withValues(alpha: 0.08), shape: BoxShape.circle), child: Icon(icon, color: AppTheme.primary)),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(subtitle, style: TextStyle(color: Colors.grey.shade600, fontSize: 11)),
        ]),
      ),
    );
  }

  Future<void> _pickImage() async {
    try {
      final List<XFile> images = await _picker.pickMultiImage(imageQuality: 85);
      if (images.isNotEmpty) {
        await _clearVideo();
        if (mounted) setState(() => _selectedMedia.addAll(images));
      }
    } catch (e) {
      debugPrint('pickImage error: $e');
      _showError('Could not pick image: $e');
    }
  }

  Future<void> _pickVideo() async {
    try {
      final XFile? video = await _picker.pickVideo(source: ImageSource.gallery);
      if (video != null) {
        final name = video.name.toLowerCase();
        if (!name.endsWith('.mp4') && !name.endsWith('.mov') && !name.endsWith('.m4v') && !name.endsWith('.avi') && !name.endsWith('.webm') && !name.endsWith('.mkv')) {
          _showError('Unsupported video format. Use MP4 or MOV.');
          return;
        }
        try {
          final bytes = await video.readAsBytes();
          if (bytes.length > 100 * 1024 * 1024) {
            _showError('Video too large (max 100MB)');
            return;
          }
        } catch (_) {}
        if (mounted) {
          setState(() {
            _selectedMedia.clear();
            _selectedVideo = video;
          });
        }
        await _initVideoPreview();
      }
    } catch (e) {
      debugPrint('pickVideo error: $e');
      _showError('Could not pick video: $e');
    }
  }

  Future<void> _initVideoPreview() async {
    await _videoPreviewController?.dispose();
    if (_selectedVideo == null) return;
    VideoPlayerController controller;
    if (kIsWeb) {
      // On web, XFile.path is a blob URL (blob:http://...)
      controller = VideoPlayerController.networkUrl(Uri.parse(_selectedVideo!.path));
    } else {
      controller = VideoPlayerController.file(File(_selectedVideo!.path));
    }
    _videoPreviewController = controller;
    try {
      await controller.initialize();
      controller.setLooping(true);
      controller.setVolume(0);
      if (mounted) setState(()=> _isVideoInitialized = true);
    } catch (e) {
      debugPrint('Video preview init failed: $e');
      if (mounted) setState(()=> _isVideoInitialized = false);
    }
  }

  Future<void> _clearVideo() async {
    await _videoPreviewController?.dispose();
    _videoPreviewController = null;
    _isVideoInitialized = false;
    if (mounted) setState(()=> _selectedVideo = null);
  }

  Future<void> _removeMediaAt(int index) async {
    if (mounted) setState(()=> _selectedMedia.removeAt(index));
  }

  Future<void> _publish() async {
    final bool hasImage = _selectedMedia.isNotEmpty;
    final bool hasVideo = _selectedVideo != null;
    if (!hasImage && !hasVideo && widget.editProduct == null) {
      _showError('Please select an image or video.');
      return;
    }
    if (_nameController.text.trim().isEmpty) {
      _showError('Please enter a product name.');
      return;
    }
    if (_priceController.text.trim().isEmpty) {
      _showError('Please enter a price.');
      return;
    }
    if (double.tryParse(_priceController.text.trim()) == null) {
      _showError('Please enter a valid price.');
      return;
    }
    if (_selectedBusiness == null) {
      _showError('Please select a business.');
      return;
    }
    if (_selectedLocation == null) {
      _showError('Please select a location.');
      return;
    }

    if (_isPublishing) return;
    if (mounted) setState(() { _isPublishing = true; _uploadProgress = 0.1; });

    try {
      final user = _supabase.auth.currentUser;
      if (user == null) throw 'Authentication required. Please sign in again.';

      String imageUrl = widget.editProduct?.imageUrl ?? '';
      String? videoUrl = widget.editProduct?.videoUrl;
      String mediaType = 'image';

      // 1. Upload Media - uses bytes, works on Web and Mobile
      if (hasVideo && _selectedVideo != null) {
        mediaType = 'video';
        final bytes = await _selectedVideo!.readAsBytes();
        if (bytes.isEmpty) throw 'Selected video is empty.';
        final ext = _selectedVideo!.name.split('.').last.toLowerCase();
        final safeExt = (ext == 'mov' || ext == 'mp4' || ext == 'm4v' || ext == 'webm' || ext == 'avi' || ext == 'mkv') ? ext : 'mp4';
        final unique = '${DateTime.now().millisecondsSinceEpoch}_${user.id.substring(0,6)}';
        final path = 'videos/${user.id}/$unique.$safeExt';
        if (mounted) setState(()=> _uploadProgress = 0.3);
        final contentType = safeExt == 'mov' ? 'video/quicktime' : safeExt == 'webm' ? 'video/webm' : 'video/mp4';
        debugPrint('Uploading video bytes=${bytes.length} to $path contentType=$contentType');
        await _supabase.storage.from('media').uploadBinary(path, bytes, fileOptions: FileOptions(cacheControl: '3600', upsert: false, contentType: contentType));
        if (mounted) setState(()=> _uploadProgress = 0.85);
        videoUrl = _supabase.storage.from('media').getPublicUrl(path);
        imageUrl = '';
      } else if (hasImage) {
        mediaType = 'image';
        final bytes = await _selectedMedia.first.readAsBytes();
        if (bytes.isEmpty) throw 'Selected image is empty.';
        final fileName = '${DateTime.now().millisecondsSinceEpoch}_${_selectedMedia.first.name}';
        final path = 'products/$fileName';
        if (mounted) setState(()=> _uploadProgress = 0.3);
        debugPrint('Uploading image bytes=${bytes.length} to $path');
        await _supabase.storage.from('media').uploadBinary(path, bytes, fileOptions: const FileOptions(cacheControl: '3600', upsert: false, contentType: 'image/jpeg'));
        if (mounted) setState(()=> _uploadProgress = 0.85);
        imageUrl = _supabase.storage.from('media').getPublicUrl(path);
        videoUrl = null;
      } else {
        mediaType = widget.editProduct?.mediaType ?? (widget.editProduct?.isVideo == true ? 'video' : 'image');
        imageUrl = widget.editProduct?.imageUrl ?? '';
        videoUrl = widget.editProduct?.videoUrl;
      }

      if (mounted) setState(()=> _uploadProgress = 0.9);
      // 2. Prepare Product Data - uses existing schema columns only
      final productData = {
        'title': _nameController.text.trim(),
        'description': _descriptionController.text.trim(),
        'price': double.tryParse(_priceController.text) ?? 0.0,
        'category': _category,
        'image_url': imageUrl,
        'video_url': videoUrl,
        'media_type': mediaType,
        'business_id': _selectedBusiness!.id,
        'business_name': _selectedBusiness!.name,
        'location': _selectedLocation!.name,
        'latitude': _selectedLocation!.latitude,
        'longitude': _selectedLocation!.longitude,
        'location_id': _selectedLocation!.id,
        'user_id': user.id,
        'visibility': 'home_discover',
      };

      // 3. Save to DB
      if (widget.editProduct != null) {
        await _supabase.from('products').update(productData).eq('id', widget.editProduct!.id).eq('user_id', user.id);
      } else {
        await _supabase.from('products').insert(productData);
      }

      if (mounted) setState(()=> _uploadProgress = 1.0);
      if (mounted) _showSuccess();
    } catch (e, st) {
      debugPrint('Publish failed: $e\n$st');
      _showError('Could not save your post. ${e.toString()}');
    } finally {
      if (mounted) setState(() { _isPublishing = false; _uploadProgress = 0; });
    }
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating));
  }

  void _showSuccess() {
    if (!mounted) return;
    setState(() => _currentStep = 3);
  }

  // --- UI HELPERS ---

  Widget _buildDesktopWrapper(Widget child) {
    if (!Responsive.isDesktop(context)) return child;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 860),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
          child: DesktopCard(padding: const EdgeInsets.all(24), child: child),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoadingInitial) {
      return const Scaffold(body: Center(child: CircularProgressIndicator(color: AppTheme.primary)));
    }
    final isDesktop = Responsive.isDesktop(context);
    if (isDesktop) {
      if (_currentStep == 3) {
        return Scaffold(
          backgroundColor: const Color(0xFFF8F9FA),
          appBar: AppBar(backgroundColor: Colors.white, elevation: 0, leading: IconButton(icon: const Icon(Icons.close, color: Colors.black), onPressed: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (c) => const MainNavigation()), (r) => false)), title: const Text('Create on Mova', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)), centerTitle: true),
          body: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: _buildSuccessScreen())),
        );
      }
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        appBar: AppBar(
          backgroundColor: Colors.white,
          elevation: 0,
          leading: IconButton(icon: const Icon(Icons.arrow_back_rounded, color: Colors.black), onPressed: () => Navigator.maybePop(context)),
          title: const Text('Create on Mova', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
          centerTitle: true,
        ),
        body: _buildDesktopTwoColumn(),
      );
    }
    final bodyContent = _buildCurrentStep();
    final scaffoldBody = isDesktop ? SingleChildScrollView(child: _buildDesktopWrapper(bodyContent)) : bodyContent;

    return Scaffold(
      backgroundColor: isDesktop ? const Color(0xFFF8F9FA) : Colors.white,
      appBar: _currentStep == 3
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              elevation: 0,
              leading: IconButton(
                icon: Icon(_currentStep == 0 ? Icons.close : Icons.arrow_back, color: Colors.black),
                onPressed: () {
                  if (_currentStep == 0) Navigator.maybePop(context);
                  else setState(() => _currentStep--);
                },
              ),
              title: const Text('Create Post', style: TextStyle(color: Colors.black, fontWeight: FontWeight.w900)),
              centerTitle: true,
            ),
      body: scaffoldBody,
      bottomNavigationBar: _currentStep == 3 ? null : _buildDesktopWrapper(_buildBottomBarContent()),
    );
  }

  Widget _buildDesktopTwoColumn() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1180),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Upload media
              Expanded(
                flex: 5,
                child: DesktopCard(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Upload media', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                      const SizedBox(height: 4),
                      Text('Drag & drop or click to choose image/video. Real uploads to Supabase Storage.', style: TextStyle(color: Colors.grey.shade600, fontSize: 12)),
                      const SizedBox(height: 16),
                      _buildMediaSelector(),
                      const SizedBox(height: 16),
                      // Media preview thumbnails already inside _buildMediaSelector
                      if (_uploadProgress > 0 && _uploadProgress < 1)
                        Column(children: [
                          LinearProgressIndicator(value: _uploadProgress, backgroundColor: Colors.grey.shade200, color: AppTheme.primary, minHeight: 6),
                          const SizedBox(height: 8),
                          Text('Uploading ${(100*_uploadProgress).toStringAsFixed(0)}%', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600)),
                        ]),
                      const SizedBox(height: 12),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12)),
                        child: Row(children: [
                          const Icon(Icons.info_outline_rounded, size: 16, color: Colors.grey),
                          const SizedBox(width: 8),
                          Expanded(child: Text('Media preview appears above. You can remove or replace before publishing.', style: TextStyle(color: Colors.grey.shade700, fontSize: 11))),
                        ]),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 24),
              // Right: Post information
              Expanded(
                flex: 6,
                child: DesktopCard(
                  padding: const EdgeInsets.all(20),
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Post information', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 16),
                        _buildTextField('Product name *', _nameController, 'e.g. Nike Air Force 1'),
                        _buildPriceField(),
                        _buildCategoryDropdown(),
                        _buildTextField('Description', _descriptionController, 'Tell buyers more about it...', maxLines: 4),
                        const SizedBox(height: 8),
                        const Text('Business *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 8),
                        _buildBusinessDropdown(),
                        const SizedBox(height: 16),
                        const Text('Location *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                        const SizedBox(height: 8),
                        _buildLocationSelector(),
                        const SizedBox(height: 16),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade100)),
                          child: Row(children: [Icon(Icons.check_circle_rounded, size: 16, color: Colors.green.shade700), const SizedBox(width: 8), Text('Stock status: In stock', style: TextStyle(color: Colors.green.shade800, fontWeight: FontWeight.w700, fontSize: 13))]),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 52,
                          child: ElevatedButton(
                            onPressed: _isPublishing ? null : _publish,
                            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                            child: _isPublishing
                                ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)), const SizedBox(width: 12), Text('Publishing ${(100*_uploadProgress).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800))])
                                : const Text('Publish Post', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                          ),
                        ),
                        if (_isPublishing) Padding(padding: const EdgeInsets.only(top: 12), child: LinearProgressIndicator(value: _uploadProgress > 0 ? _uploadProgress : null, backgroundColor: Colors.grey.shade200, color: AppTheme.primary)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBusinessDropdown() {
    if (_userBusinesses.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.orange.shade100)),
        child: Row(children: [
          Icon(Icons.business_rounded, color: Colors.orange.shade700, size: 18),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('No business yet', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)), Text('Create a business to publish posts.', style: TextStyle(color: Colors.grey.shade700, fontSize: 11))])),
          TextButton(onPressed: () {}, child: const Text('Create')),
        ]),
      );
    }
    if (_userBusinesses.length == 1) {
      final b = _userBusinesses.first;
      return InkWell(
        onTap: () => _showBusinessPickerDialog(),
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
          child: Row(children: [
            CircleAvatar(radius: 18, backgroundImage: b.logoUrl.isNotEmpty ? NetworkImage(b.logoUrl) : null, backgroundColor: Colors.grey.shade100, child: b.logoUrl.isEmpty ? Text(b.name.isNotEmpty ? b.name[0].toUpperCase() : '?') : null),
            const SizedBox(width: 10),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(b.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)), Text(b.category, style: TextStyle(color: Colors.grey.shade600, fontSize: 11))])),
            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.grey),
          ]),
        ),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _selectedBusiness?.id,
          isExpanded: true,
          items: _userBusinesses.map((b) => DropdownMenuItem(value: b.id, child: Row(children: [CircleAvatar(radius: 14, backgroundImage: b.logoUrl.isNotEmpty ? NetworkImage(b.logoUrl) : null, child: b.logoUrl.isEmpty ? Text(b.name[0].toUpperCase(), style: const TextStyle(fontSize: 10)) : null), const SizedBox(width: 8), Expanded(child: Text(b.name, overflow: TextOverflow.ellipsis))]))).toList(),
          onChanged: (v) async {
            final b = _userBusinesses.firstWhere((e) => e.id == v);
            setState(() => _selectedBusiness = b);
            await _loadBusinessLocations(b.id);
            if (mounted) setState(() {});
          },
        ),
      ),
    );
  }

  void _showBusinessPickerDialog() {
    if (_userBusinesses.length <= 1) return;
    showDialog(context: context, builder: (ctx) => Dialog(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)), child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: Padding(padding: const EdgeInsets.all(16), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Text('Select Business', style: TextStyle(fontWeight: FontWeight.w900)),
      const SizedBox(height: 12),
      ..._userBusinesses.map((b) => ListTile(leading: CircleAvatar(radius: 18, backgroundImage: b.logoUrl.isNotEmpty ? NetworkImage(b.logoUrl) : null), title: Text(b.name, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(b.category), selected: _selectedBusiness?.id == b.id, onTap: () async { Navigator.pop(ctx); setState(()=> _selectedBusiness = b); await _loadBusinessLocations(b.id); if (mounted) setState((){}); })),
    ])))));
  }

  Widget _buildLocationSelector() {
    if (_selectedBusiness == null) {
      return Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: Colors.grey.shade50, borderRadius: BorderRadius.circular(12)), child: const Text('Select a business first', style: TextStyle(color: Colors.grey, fontSize: 12)));
    }
    if (_savedLocations.isEmpty) {
      return InkWell(
        onTap: _showAddLocationSheet,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(12), border: Border.all(color: AppTheme.primary.withValues(alpha: 0.15))),
          child: Row(children: [Container(padding: const EdgeInsets.all(8), decoration: BoxDecoration(color: Colors.white, shape: BoxShape.circle), child: const Icon(Icons.add_location_alt_rounded, color: AppTheme.primary, size: 18)), const SizedBox(width: 10), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [const Text('Add a location', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13)), Text('Required for map & discovery', style: TextStyle(color: Colors.grey.shade600, fontSize: 11))])), const Icon(Icons.chevron_right_rounded, color: Colors.grey)]),
        ),
      );
    }
    return Column(children: [
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade200)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: _selectedLocation?.id,
            isExpanded: true,
            items: _savedLocations.map((l) => DropdownMenuItem(value: l.id, child: Row(children: [const Icon(Icons.location_on_rounded, size: 14, color: AppTheme.primary), const SizedBox(width: 6), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(l.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13), overflow: TextOverflow.ellipsis), Text(l.address, style: TextStyle(color: Colors.grey.shade600, fontSize: 11), overflow: TextOverflow.ellipsis)]))]))).toList(),
            onChanged: (v) => setState(()=> _selectedLocation = _savedLocations.firstWhere((e) => e.id == v)),
          ),
        ),
      ),
      const SizedBox(height: 8),
      Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: _showAddLocationSheet, icon: const Icon(Icons.add_rounded, size: 14), label: const Text('Add new location', style: TextStyle(fontSize: 12)))),
    ]);
  }

  Widget _buildBottomBarContent() {
    bool isQuickMode = _selectedBusiness != null && _selectedLocation != null && _currentStep == 0;
    bool isFinish = _currentStep == 1 || isQuickMode;
    return ElevatedButton(
      onPressed: _isPublishing ? null : (isFinish ? _publish : () => setState(() => _currentStep++)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppTheme.primary,
        minimumSize: const Size(double.infinity, 56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: _isPublishing
          ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
          : Text(isFinish ? 'Post' : 'Next', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
    );
  }

  Widget _buildCurrentStep() {
    if (_currentStep == 3) return _buildSuccessScreen();
    if (_currentStep == 2) return _buildPublishingOverlay();

    if (_selectedBusiness != null && _selectedLocation != null && _currentStep == 0) {
      return _buildQuickModeStep();
    }

    switch (_currentStep) {
      case 0: return _buildMediaAndDetailsStep();
      case 1: return _buildBusinessAndLocationStep();
      default: return _buildSuccessScreen();
    }
  }

  Widget _buildQuickModeStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.green.shade50,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                const Icon(Icons.bolt, color: Colors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Your business is already set up!', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.green)),
                      Text('Using saved business and location for faster posting.', style: TextStyle(color: Colors.green.shade700, fontSize: 12)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),

          Row(
            children: [
              CircleAvatar(radius: 20, backgroundColor: Colors.grey.shade100, backgroundImage: _selectedBusiness!.logoUrl.isNotEmpty ? NetworkImage(_selectedBusiness!.logoUrl) : null, onBackgroundImageError: _selectedBusiness!.logoUrl.isNotEmpty ? (_, __) {} : null, child: _selectedBusiness!.logoUrl.isEmpty ? Text(_selectedBusiness!.name.isNotEmpty ? _selectedBusiness!.name[0].toUpperCase() : '?') : null),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(_selectedBusiness!.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    Row(
                      children: [
                        const Icon(Icons.location_on, size: 12, color: Colors.grey),
                        const SizedBox(width: 4),
                        Text(_selectedLocation!.name, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton(onPressed: () => setState(() => _currentStep = 1), child: const Text('Change')),
            ],
          ),
          const Divider(height: 40),

          _buildMediaSelector(),
          const SizedBox(height: 32),
          
          const Text('Product Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildTextField('Product name *', _nameController, 'Nike Air Force 1'),
          _buildPriceField(),
          _buildCategoryDropdown(),
          
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildMediaAndDetailsStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildMediaSelector(),
          const SizedBox(height: 32),
          
          const Text('Product Details', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildTextField('Product name *', _nameController, 'e.g. Nike Air Force 1'),
          _buildPriceField(),
          _buildCategoryDropdown(),
          _buildTextField('Description', _descriptionController, 'Tell buyers more about it...', maxLines: 4),
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildMediaSelector() {
    final hasVideo = _selectedVideo != null;
    final hasImage = _selectedMedia.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GestureDetector(
          onTap: _isPublishing ? null : _pickMedia,
          child: Container(
            width: double.infinity,
            height: Responsive.isDesktop(context) ? 320 : 220,
            decoration: BoxDecoration(
              color: const Color(0xFFF1F3F5),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.1), width: 2),
            ),
            child: hasVideo
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(24),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (_isVideoInitialized && _videoPreviewController != null)
                          FittedBox(
                            fit: BoxFit.cover,
                            child: SizedBox(
                              width: _videoPreviewController!.value.size.width,
                              height: _videoPreviewController!.value.size.height,
                              child: VideoPlayer(_videoPreviewController!),
                            ),
                          )
                        else
                          Container(
                            color: Colors.grey.shade100,
                            child: Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.primary))),
                          ),
                        Center(
                          child: GestureDetector(
                            onTap: () {
                              if (_videoPreviewController == null) return;
                              setState(() {
                                if (_videoPreviewController!.value.isPlaying) {
                                  _videoPreviewController!.pause();
                                } else {
                                  _videoPreviewController!.play();
                                }
                              });
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), shape: BoxShape.circle),
                              child: Icon(_videoPreviewController?.value.isPlaying == true ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white, size: 28),
                            ),
                          ),
                        ),
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(100)),
                            child: const Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.videocam_rounded, color: Colors.white, size: 14), SizedBox(width: 4), Text('Video preview', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700))]),
                          ),
                        ),
                        if (_isPublishing)
                          Positioned(
                            bottom: 0,
                            left: 0,
                            right: 0,
                            child: LinearProgressIndicator(value: _uploadProgress > 0 ? _uploadProgress : null, backgroundColor: Colors.white24, color: AppTheme.primary, minHeight: 4),
                          ),
                        Positioned(
                          top: 12,
                          right: 12,
                          child: GestureDetector(
                            onTap: _clearVideo,
                            child: Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.6), shape: BoxShape.circle),
                              child: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : hasImage
                    ? ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: _buildWebCompatibleImage(_selectedMedia.first, fit: BoxFit.cover, width: double.infinity, height: Responsive.isDesktop(context) ? 320 : 220),
                      )
                    : Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
                            child: const Icon(Icons.add_a_photo_rounded, color: AppTheme.primary, size: 32),
                          ),
                          const SizedBox(height: 12),
                          const Text('Add Photo or Video', style: TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary)),
                          const SizedBox(height: 4),
                          const Text('Tap to choose • MP4, MOV supported', style: TextStyle(color: Colors.grey, fontSize: 12)),
                          const SizedBox(height: 6),
                          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)), child: Row(children: [Icon(Icons.image_rounded, size: 12, color: AppTheme.primary), SizedBox(width: 4), Text('Image', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))])),
                            SizedBox(width: 8),
                            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8)), child: Row(children: [Icon(Icons.videocam_rounded, size: 12, color: AppTheme.teal), SizedBox(width: 4), Text('Video', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700))])),
                          ]),
                          if (Responsive.isDesktop(context)) ...[
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(100), border: Border.all(color: Colors.grey.shade200)),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(Icons.cloud_upload_rounded, size: 14, color: Colors.grey.shade600), SizedBox(width: 6), Text('Drag & drop supported on desktop', style: TextStyle(fontSize: 11, color: Colors.grey.shade600))]),
                            ),
                          ],
                        ],
                      ),
          ),
        ),
        if (hasVideo) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(child: Text(_selectedVideo!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.grey.shade700, fontSize: 12))),
            TextButton.icon(onPressed: _clearVideo, icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Colors.red), label: const Text('Remove', style: TextStyle(color: Colors.red, fontSize: 13))),
            TextButton.icon(onPressed: () { if (_videoPreviewController != null) setState(()=> _videoPreviewController!.value.isPlaying ? _videoPreviewController!.pause() : _videoPreviewController!.play()); }, icon: Icon(_videoPreviewController?.value.isPlaying == true ? Icons.pause_rounded : Icons.play_arrow_rounded, size: 16), label: Text(_videoPreviewController?.value.isPlaying == true ? 'Pause' : 'Play')),
          ]),
          if (_isPublishing) Padding(padding: const EdgeInsets.only(top: 8), child: LinearProgressIndicator(value: _uploadProgress, backgroundColor: Colors.grey.shade200, color: AppTheme.primary)),
        ],
        if (hasImage) ...[
          const SizedBox(height: 12),
          SizedBox(
            height: 80,
            child: ListView.builder(
              scrollDirection: Axis.horizontal,
              itemCount: _selectedMedia.length + 1,
              itemBuilder: (context, index) {
                if (index == _selectedMedia.length) {
                  return GestureDetector(
                    onTap: _pickMedia,
                    child: Container(
                      width: 80,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(color: const Color(0xFFF1F3F5), borderRadius: BorderRadius.circular(16)),
                      child: const Icon(Icons.add, color: Colors.grey),
                    ),
                  );
                }
                return Stack(
                  children: [
                    Container(
                      width: 80,
                      margin: const EdgeInsets.only(right: 12),
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(borderRadius: BorderRadius.circular(16)),
                      child: _buildWebCompatibleImage(_selectedMedia[index], fit: BoxFit.cover),
                    ),
                    Positioned(
                      top: 4,
                      right: 16,
                      child: GestureDetector(
                        onTap: () => _removeMediaAt(index),
                        child: const CircleAvatar(radius: 10, backgroundColor: Colors.black54, child: Icon(Icons.close, color: Colors.white, size: 12)),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
        if (_isPublishing && hasVideo)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('Uploading video... ${(100*_uploadProgress).toStringAsFixed(0)}%', style: TextStyle(color: Colors.grey.shade600, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
      ],
    );
  }

  Widget _buildWebCompatibleImage(XFile file, {BoxFit? fit, double? width, double? height}) {
    // Browser-safe: always use bytes -> Image.memory, works on Web and Mobile
    return FutureBuilder<Uint8List>(
      future: file.readAsBytes(),
      builder: (context, snapshot) {
        if (snapshot.hasData && snapshot.data!.isNotEmpty) {
          return Image.memory(snapshot.data!, fit: fit, width: width, height: height, gaplessPlayback: true, errorBuilder: (_, __, ___) => Container(color: Colors.grey.shade100, child: const Icon(Icons.broken_image_outlined, color: Colors.grey)));
        }
        if (snapshot.hasError) {
          return Container(color: Colors.grey.shade100, child: const Icon(Icons.broken_image_outlined, color: Colors.grey));
        }
        return Container(color: Colors.grey.shade50, child: const Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))));
      },
    );
  }

  Widget _buildTextField(String label, TextEditingController controller, String hint, {int maxLines = 1}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          RichText(text: TextSpan(style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13), children: [
            TextSpan(text: label.replaceAll(' *', '')),
            if (label.contains('*')) const TextSpan(text: ' *', style: TextStyle(color: Colors.red)),
          ])),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            maxLines: maxLines,
            decoration: InputDecoration(
              hintText: hint,
              fillColor: const Color(0xFFF8F9FA),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPriceField() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Price *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          TextField(
            controller: _priceController,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              hintText: '0.00',
              suffixText: 'TSh',
              fillColor: const Color(0xFFF8F9FA),
              filled: true,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCategoryDropdown() {
    final categories = ['Fashion', 'Electronics', 'Food', 'Beauty', 'Home', 'Services'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Category *', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(color: const Color(0xFFF8F9FA), borderRadius: BorderRadius.circular(16)),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _category,
                isExpanded: true,
                items: categories.map((c) => DropdownMenuItem(value: c, child: Text(c))).toList(),
                onChanged: (v) => setState(() => _category = v!),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBusinessAndLocationStep() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Business', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          _buildBusinessPicker(),
          
          const SizedBox(height: 32),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Location', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              if (_savedLocations.isNotEmpty)
                TextButton(onPressed: _showAddLocationSheet, child: const Text('+ Add new')),
            ],
          ),
          const SizedBox(height: 16),
          if (_savedLocations.isEmpty)
            _buildEmptyLocationState()
          else
            _buildSavedLocationsList(),
          
          const SizedBox(height: 100),
        ],
      ),
    );
  }

  Widget _buildBusinessPicker() {
    if (_userBusinesses.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: Colors.grey.shade100)),
        child: Row(children: [const Icon(Icons.business_outlined, color: Colors.grey), const SizedBox(width: 12), const Expanded(child: Text('No business profile found', style: TextStyle(fontWeight: FontWeight.w700))), TextButton(onPressed: () {}, child: const Text('Create'))]),
      );
    }
    final b = _selectedBusiness!;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.grey.shade100),
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 24,
            backgroundImage: b.logoUrl.isNotEmpty ? NetworkImage(b.logoUrl) : null,
            backgroundColor: Colors.grey.shade100,
            child: b.logoUrl.isEmpty ? Text(b.name.isNotEmpty ? b.name[0].toUpperCase() : '?') : null,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(b.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(b.category, style: const TextStyle(color: Colors.grey, fontSize: 12)),
              ],
            ),
          ),
          if (_userBusinesses.length > 1) TextButton(onPressed: _showBusinessPickerDialog, child: const Text('Change')),
        ],
      ),
    );
  }

  Widget _buildEmptyLocationState() {
    return GestureDetector(
      onTap: _showAddLocationSheet,
      child: Container(
        padding: const EdgeInsets.all(32),
        width: double.infinity,
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FA),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.primary.withValues(alpha: 0.1), style: BorderStyle.none),
        ),
        child: const Column(
          children: [
            Icon(Icons.add_location_alt_rounded, color: AppTheme.primary, size: 40),
            SizedBox(height: 16),
            Text('Set up your business location', style: TextStyle(fontWeight: FontWeight.w800)),
            Text('Required for customers to find you on the map.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey, fontSize: 12)),
          ],
        ),
      ),
    );
  }

  Widget _buildSavedLocationsList() {
    return Column(
      children: _savedLocations.map((loc) {
        final isSelected = _selectedLocation?.id == loc.id;
        return GestureDetector(
          onTap: () => setState(() => _selectedLocation = loc),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected ? Colors.red.shade50 : Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: isSelected ? AppTheme.primary : Colors.grey.shade100, width: 2),
            ),
            child: Row(
              children: [
                Icon(Icons.location_on_rounded, color: isSelected ? AppTheme.primary : Colors.grey),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loc.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                      Text(loc.address, style: const TextStyle(color: Colors.grey, fontSize: 12)),
                    ],
                  ),
                ),
                if (loc.isDefault)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(8)),
                    child: const Text('Default', style: TextStyle(color: Colors.blue, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  void _showAddLocationSheet() {
    if (Responsive.isDesktop(context)) {
      showDialog(
        context: context,
        builder: (ctx) => Dialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.of(ctx).size.height * 0.85),
            child: _AddLocationSheet(
              businessId: _selectedBusiness?.id ?? '',
              onLocationAdded: (loc) {
                setState(() {
                  _savedLocations.add(loc);
                  _selectedLocation = loc;
                });
              },
            ),
          ),
        ),
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AddLocationSheet(
        businessId: _selectedBusiness?.id ?? '',
        onLocationAdded: (loc) {
          setState(() {
            _savedLocations.add(loc);
            _selectedLocation = loc;
          });
        },
      ),
    );
  }

  Widget _buildPublishingOverlay() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (_selectedVideo != null && _uploadProgress > 0 && _uploadProgress < 1)
              SizedBox(width: 200, child: LinearProgressIndicator(value: _uploadProgress, backgroundColor: Colors.grey.shade200, color: AppTheme.primary, minHeight: 6))
            else
              const CircularProgressIndicator(color: AppTheme.primary),
            const SizedBox(height: 24),
            Text(_selectedVideo != null ? 'Uploading video...' : 'Publishing...', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 8),
            Text(_selectedVideo != null ? 'Large videos may take a moment. Keep the app open.' : 'Your product will be live in a few seconds.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600)),
            if (_selectedVideo != null && _uploadProgress > 0) Padding(padding: const EdgeInsets.only(top: 12), child: Text('${(100*_uploadProgress).toStringAsFixed(0)}%', style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.primary))),
          ],
        ),
      ),
    );
  }

  Widget _buildSuccessScreen() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: const BoxDecoration(color: Colors.green, shape: BoxShape.circle),
              child: const Icon(Icons.check, color: Colors.white, size: 64),
            ),
            const SizedBox(height: 32),
            const Text('Product Posted!', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            Text('Your product has been published successfully and is now visible on Mova.', textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade600, fontSize: 16)),
            const SizedBox(height: 48),
            ElevatedButton(
              onPressed: () => Navigator.pushAndRemoveUntil(context, MaterialPageRoute(builder: (c) => const MainNavigation()), (r) => false),
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, minimumSize: const Size(double.infinity, 56), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16))),
              child: const Text('Go to Home', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: () async {
                await _clearVideo();
                if (!mounted) return;
                setState(() {
                  _currentStep = 0;
                  _selectedMedia = [];
                  _nameController.clear();
                  _priceController.clear();
                  _descriptionController.clear();
                });
              },
              child: const Text('Create Another Post', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.primary)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    if (Responsive.isDesktop(context)) return const SizedBox.shrink();
    bool isQuickMode = _selectedBusiness != null && _selectedLocation != null && _currentStep == 0;
    bool isFinish = _currentStep == 1 || isQuickMode;
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.05), blurRadius: 10, offset: const Offset(0, -5))],
      ),
      child: ElevatedButton(
        onPressed: _isPublishing ? null : (isFinish ? _publish : () => setState(() => _currentStep++)),
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          minimumSize: const Size(double.infinity, 56),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        child: _isPublishing
            ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
            : Text(isFinish ? 'Post' : 'Next', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      ),
    );
  }
}

class _AddLocationSheet extends StatefulWidget {
  final String businessId;
  final Function(BusinessLocation) onLocationAdded;

  const _AddLocationSheet({required this.businessId, required this.onLocationAdded});

  @override
  State<_AddLocationSheet> createState() => _AddLocationSheetState();
}

class _AddLocationSheetState extends State<_AddLocationSheet> {
  final _nameController = TextEditingController();
  final _addressController = TextEditingController();
  final MapController _mapController = MapController();
  LatLng _selectedLatLng = const LatLng(-6.7460, 39.2120);
  LatLng? _userLatLng;
  bool _isSaving = false;
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _getCurrentLocation();
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      
      if (permission == LocationPermission.whileInUse || permission == LocationPermission.always) {
        final position = await Geolocator.getCurrentPosition();
        final latLng = LatLng(position.latitude, position.longitude);
        setState(() {
          _selectedLatLng = latLng;
          _userLatLng = latLng;
          _isLocating = false;
        });
        _mapController.move(latLng, 15.0);
        _reverseGeocode(position.latitude, position.longitude);
      } else {
        setState(() => _isLocating = false);
      }
    } catch (e) {
      debugPrint('Error getting current location: $e');
      setState(() => _isLocating = false);
    }
  }

  Future<void> _reverseGeocode(double lat, double lng) async {
    try {
      final url = GeoapifyConfig.getReverseGeocodingUrl(lat, lng);
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['features'] != null && data['features'].isNotEmpty) {
          final address = data['features'][0]['properties']['formatted'];
          if (mounted) {
            setState(() {
              _addressController.text = address;
            });
          }
        }
      }
    } catch (e) {
      debugPrint('Reverse geocode error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: const BoxDecoration(
        color: Colors.white, 
        borderRadius: BorderRadius.vertical(top: Radius.circular(32))
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade200, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 24),
          const Text('Select Location', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 24),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildLabel('Location Name'),
                  TextField(
                    controller: _nameController, 
                    decoration: InputDecoration(
                      hintText: 'e.g. Makongo Branch',
                      fillColor: const Color(0xFFF8F9FA),
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    )
                  ),
                  const SizedBox(height: 16),
                  _buildLabel('Address'),
                  TextField(
                    controller: _addressController, 
                    decoration: InputDecoration(
                      hintText: 'Kariakoo, Dar es Salaam',
                      fillColor: const Color(0xFFF8F9FA),
                      filled: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
                    )
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Pin on Map', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                      TextButton.icon(
                        onPressed: _isLocating ? null : _getCurrentLocation,
                        icon: _isLocating 
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.my_location, size: 16),
                        label: const Text('Use current location', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 350,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24), 
                      border: Border.all(color: Colors.grey.shade100, width: 2)
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: Stack(
                        children: [
                          FlutterMap(
                            mapController: _mapController,
                            options: MapOptions(
                              initialCenter: _selectedLatLng,
                              initialZoom: 14.0,
                              onTap: (p, ll) {
                                setState(() => _selectedLatLng = ll);
                                _reverseGeocode(ll.latitude, ll.longitude);
                              },
                            ),
                            children: [
                              TileLayer(
                                urlTemplate: GeoapifyConfig.getTileUrl('osm-carto'),
                                userAgentPackageName: 'com.example.victory',
                              ),
                              MarkerLayer(markers: [
                                if (_userLatLng != null)
                                  Marker(
                                    point: _userLatLng!,
                                    width: 20,
                                    height: 20,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        color: Colors.blue.withValues(alpha: 0.3),
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                      ),
                                      child: Center(
                                        child: Container(
                                          width: 10,
                                          height: 10,
                                          decoration: const BoxDecoration(color: Colors.blue, shape: BoxShape.circle),
                                        ),
                                      ),
                                    ),
                                  ),
                                Marker(
                                  point: _selectedLatLng, 
                                  width: 40,
                                  height: 40,
                                  child: const Icon(Icons.location_on, color: AppTheme.primary, size: 40)
                                ),
                              ]),
                            ],
                          ),
                          Positioned(
                            bottom: 12,
                            right: 12,
                            child: ElevatedButton(
                              onPressed: _isSaving ? null : _saveLocation,
                              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.primary, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                              child: _isSaving ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) : const Text('Save Location', style: TextStyle(fontWeight: FontWeight.w800)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabel(String text) => Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)));

  Future<void> _saveLocation() async {
    if (_nameController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Please enter a location name')));
      return;
    }
    if (widget.businessId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No business selected')));
      return;
    }
    setState(() => _isSaving = true);
    try {
      final loc = BusinessLocation(
        id: '',
        businessId: widget.businessId,
        name: _nameController.text.trim(),
        address: _addressController.text.trim().isEmpty ? _nameController.text.trim() : _addressController.text.trim(),
        latitude: _selectedLatLng.latitude,
        longitude: _selectedLatLng.longitude,
        isDefault: false,
        createdAt: DateTime.now(),
      );
      final saved = await BusinessLocationService().addLocation(loc);
      if (mounted) {
        widget.onLocationAdded(saved);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Failed to save location: $e')));
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }
}
