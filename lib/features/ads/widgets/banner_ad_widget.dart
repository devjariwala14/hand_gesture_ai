import 'package:flutter/foundation.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:material_ui/material_ui.dart';

class BannerAdWidget extends StatefulWidget {
  const BannerAdWidget({super.key});

  @override
  State<BannerAdWidget> createState() => _BannerAdWidgetState();
}

class _BannerAdWidgetState extends State<BannerAdWidget> {
  // Your actual AdMob banner unit ID.
  static const String _liveAdUnitId = 'ca-app-pub-1970570142696812/2918557668';

  // Google's official Android test banner ID.
  static const String _testAdUnitId = 'ca-app-pub-3940256099942544/9214589741';

  String get _adUnitId => kDebugMode ? _testAdUnitId : _liveAdUnitId;

  BannerAd? _bannerAd;
  bool _isLoaded = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();

    if (_bannerAd == null && !_isLoaded) {
      _loadBannerAd();
    }
  }

  Future<void> _loadBannerAd() async {
    final width = MediaQuery.sizeOf(context).width.truncate();

    final size = await AdSize.getLargeAnchoredAdaptiveBannerAdSize(width);

    if (!mounted || size == null) return;

    final banner = BannerAd(
      adUnitId: _adUnitId,
      request: const AdRequest(),
      size: size,
      listener: BannerAdListener(
        onAdLoaded: (ad) {
          if (!mounted) {
            ad.dispose();
            return;
          }

          setState(() {
            _isLoaded = true;
          });
        },
        onAdFailedToLoad: (ad, error) {
          debugPrint('Banner ad failed: $error');

          ad.dispose();

          if (!mounted) return;

          setState(() {
            _bannerAd = null;
            _isLoaded = false;
          });
        },
      ),
    );

    if (!mounted) {
      banner.dispose();
      return;
    }

    setState(() {
      _bannerAd = banner;
    });

    await banner.load();
  }

  @override
  void dispose() {
    _bannerAd?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final banner = _bannerAd;

    if (!_isLoaded || banner == null) {
      return const SizedBox.shrink();
    }

    return SafeArea(
      top: false,
      child: Container(
        width: double.infinity,
        color: Colors.white,
        alignment: Alignment.center,
        child: SizedBox(
          width: banner.size.width.toDouble(),
          height: banner.size.height.toDouble(),
          child: AdWidget(ad: banner),
        ),
      ),
    );
  }
}
