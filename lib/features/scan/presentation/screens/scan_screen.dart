// Handles image capture, on-device acne analysis, and scan result presentation.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../core/services/acne_classifier_service.dart';
import '../../../../core/services/feed_search_bridge.dart';
import '../../../../core/theme/app_colors.dart';

class ScanScreen extends StatefulWidget {
  const ScanScreen({super.key});

  @override
  State<ScanScreen> createState() => _ScanScreenState();
}

class _ScanScreenState extends State<ScanScreen> {
  static const Color _bg = Color(0xFFFFFFFF);
  static const Color _surfaceSoft = Color(0xFFF4F4F5);
  static const Color _hairline = Color(0xFFEFEFEF);
  static const Color _ink = Color(0xFF111111);
  static const Color _inkSecondary = Color(0xFF52525B);
  static const Color _inkTertiary = Color(0xFF8E8E93);

  final ImagePicker _picker = ImagePicker();

  File? _selectedImage;
  AcneScanResult? _result;
  bool _isAnalyzing = false;
  String? _error;

  Future<void> _pickAndScan(ImageSource source) async {
    HapticFeedback.selectionClick();
    try {
      final picked = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 90,
      );
      if (picked == null || !mounted) return;

      final file = File(picked.path);
      setState(() {
        _selectedImage = file;
        _result = null;
        _error = null;
        _isAnalyzing = true;
      });

      final prediction =
          await AcneClassifierService.instance.analyzeImage(file);
      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _result = prediction;
        _isAnalyzing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString().replaceFirst('Exception: ', '');
        _isAnalyzing = false;
      });
    }
  }

  void _resetScan() {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedImage = null;
      _result = null;
      _error = null;
      _isAnalyzing = false;
    });
  }

  void _filterFeedForResult() {
    final keyword = _result?.searchKeyword ?? 'acne';
    HapticFeedback.lightImpact();
    FeedSearchBridge.instance.openHomeWithSearch(keyword);
  }

  @override
  Widget build(BuildContext context) {
    final topInset = MediaQuery.viewPaddingOf(context).top;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;

    return Scaffold(
      backgroundColor: _bg,
      body: ListView(
        physics: const BouncingScrollPhysics(
          parent: AlwaysScrollableScrollPhysics(),
        ),
        padding: EdgeInsets.fromLTRB(
          18,
          topInset + 14,
          18,
          bottomInset + 116,
        ),
        children: [
          // 1. Minimal Editorial Header
          Row(
            children: [
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Smart scan',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 25,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.7,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'On-device acne screening · Private to your phone',
                      style: TextStyle(
                        color: _inkTertiary,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (_selectedImage != null)
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _resetScan,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                    child: Text(
                      'Reset',
                      style: TextStyle(
                        color: AppColors.primary,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 20),

          // 2. Clean 4:3 Photo Preview / Guide Frame
          _buildPreviewFrame(),

          const SizedBox(height: 18),

          // 3. Analyzing State / Error / Result Block
          if (_isAnalyzing)
            _buildAnalyzingState()
          else if (_error != null)
            _buildErrorBlock()
          else if (_result != null)
            _buildResultBlock(_result!)
          else
            _buildCaptureActions(),

          const SizedBox(height: 24),
          const Divider(height: 1, thickness: 0.85, color: _hairline),
          const SizedBox(height: 14),

          // 4. Quiet Medical & Privacy Footer (zero bulky alert boxes)
          const Text(
            'Runs locally on your device — photos are never uploaded unless you post them. '
            'Estimates are for community discovery only and do not replace a dermatologist.',
            style: TextStyle(
              color: _inkTertiary,
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewFrame() {
    return AspectRatio(
      aspectRatio: 4 / 3,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Container(
          decoration: BoxDecoration(
            color: _surfaceSoft,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: _hairline, width: 1),
          ),
          child: _selectedImage != null
              ? Stack(
                  fit: StackFit.expand,
                  children: [
                    Image.file(
                      _selectedImage!,
                      fit: BoxFit.cover,
                    ),
                    if (_isAnalyzing)
                      Container(
                        color: Colors.black.withValues(alpha: 0.36),
                        alignment: Alignment.center,
                        child: const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: Colors.white,
                          ),
                        ),
                      ),
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: const BoxDecoration(
                        color: _bg,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.center_focus_weak_rounded,
                        size: 26,
                        color: _ink,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Capture or pick a clear close-up',
                      style: TextStyle(
                        color: _ink,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Good natural lighting gives the best match',
                      style: TextStyle(
                        color: _inkTertiary,
                        fontSize: 12.5,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _buildCaptureActions() {
    return Column(
      children: [
        Material(
          color: _ink,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _pickAndScan(ImageSource.camera),
            child: const SizedBox(
              width: double.infinity,
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.camera_alt_outlined, color: Colors.white, size: 19),
                  SizedBox(width: 8),
                  Text(
                    'Open camera',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Material(
          color: _surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _pickAndScan(ImageSource.gallery),
            child: const SizedBox(
              width: double.infinity,
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.photo_library_outlined, color: _ink, size: 19),
                  SizedBox(width: 8),
                  Text(
                    'Choose from gallery',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: -0.15,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAnalyzingState() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 14),
      child: Column(
        children: [
          Text(
            'Analyzing photo on device...',
            style: TextStyle(
              color: _ink,
              fontSize: 15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.2,
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Checking acne grading patterns locally',
            style: TextStyle(color: _inkTertiary, fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBlock() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _error!,
          style: const TextStyle(
            color: Colors.redAccent,
            fontSize: 13.5,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 14),
        _buildCaptureActions(),
      ],
    );
  }

  Widget _buildResultBlock(AcneScanResult result) {
    final pct = (result.confidence * 100).round();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Expanded(
              child: Text(
                result.gradeLabel,
                style: const TextStyle(
                  color: _ink,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.45,
                ),
              ),
            ),
            Text(
              '$pct% match',
              style: const TextStyle(
                color: AppColors.primary,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: LinearProgressIndicator(
            value: result.confidence,
            minHeight: 5,
            color: AppColors.primary,
            backgroundColor: _surfaceSoft,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          result.summary,
          style: const TextStyle(
            color: _inkSecondary,
            fontSize: 13.5,
            height: 1.45,
          ),
        ),
        const SizedBox(height: 18),

        // Primary Action: Jump to Home Feed filtered to Acne posts!
        Material(
          color: AppColors.primary,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: _filterFeedForResult,
            child: const SizedBox(
              width: double.infinity,
              height: 48,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'View similar acne posts',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.15,
                    ),
                  ),
                  SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
                ],
              ),
            ),
          ),
        ),

        const SizedBox(height: 10),

        // Secondary Action: Scan Another
        Material(
          color: _surfaceSoft,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: () => _pickAndScan(ImageSource.gallery),
            child: const SizedBox(
              width: double.infinity,
              height: 46,
              child: Center(
                child: Text(
                  'Try another photo',
                  style: TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
