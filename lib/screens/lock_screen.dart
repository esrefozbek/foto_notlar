import 'package:material_ui/material_ui.dart';

import '../services/security_service.dart';
import '../services/app_background_service.dart';
import '../widgets/mat_transparent.dart';
import '../widgets/note_file_image.dart';

enum LockScreenMode { setup, unlock, changePin }

class LockScreen extends StatefulWidget {
  final LockScreenMode mode;
  final VoidCallback? onSuccess;
  final bool canCancel;

  const LockScreen({
    super.key,
    required this.mode,
    this.onSuccess,
    this.canCancel = false,
  });

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _enteredPin = '';
  String _firstEnteredPin = ''; // Kurulum veya PIN değiştirirken ilk girilen

  int _setupStep = 0; // 0: Yeni PIN gir, 1: Onayla
  int _changeStep =
      0; // 0: Mevcut PIN'i doğrula, 1: Yeni PIN gir, 2: Yeni PIN'i onayla

  String _errorMessage = '';
  bool _isBiometricsAvailable = false;
  bool _isBiometricsEnabled = false;
  String? _appBackgroundImagePath;
  double _backgroundOpacity = 0.18;
  String _backgroundFit = 'cover';
  String _backgroundAlignment = 'center';

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
    _loadAppBackground();
  }

  Future<void> _loadAppBackground() async {
    final path = await AppBackgroundService.loadLockPath();
    final settings = await AppBackgroundService.loadDisplaySettings(
      lockScreen: true,
    );
    if (mounted) {
      setState(() {
        _appBackgroundImagePath = path;
        _backgroundOpacity = settings.opacity;
        _backgroundFit = settings.fit;
        _backgroundAlignment = settings.alignment;
      });
    }
  }

  Future<void> _checkBiometrics() async {
    final available = await SecurityService.isBiometricsAvailable();
    final enabled = await SecurityService.isBiometricsEnabled();

    if (mounted) {
      setState(() {
        _isBiometricsAvailable = available;
        _isBiometricsEnabled = enabled;
      });

      // Kilit açma modundaysak ve parmak izi açıksa otomatik sor
      if (widget.mode == LockScreenMode.unlock && available && enabled) {
        _authenticateBiometric();
      }
    }
  }

  Future<void> _authenticateBiometric() async {
    final success = await SecurityService.authenticateWithBiometrics();
    if (success && mounted) {
      _unlockSuccess();
    }
  }

  void _onNumberTap(int number) {
    if (_enteredPin.length < 4) {
      setState(() {
        _errorMessage = '';
        _enteredPin += number.toString();
      });

      if (_enteredPin.length == 4) {
        _processPin();
      }
    }
  }

  void _onBackspace() {
    if (_enteredPin.isNotEmpty) {
      setState(() {
        _errorMessage = '';
        _enteredPin = _enteredPin.substring(0, _enteredPin.length - 1);
      });
    }
  }

  Future<void> _processPin() async {
    final pin = _enteredPin;

    if (widget.mode == LockScreenMode.unlock) {
      final isValid = await SecurityService.verifyPin(pin);
      if (isValid) {
        _unlockSuccess();
      } else {
        setState(() {
          _errorMessage = 'Hatalı PIN kodu! Tekrar deneyin.';
          _enteredPin = '';
        });
      }
    } else if (widget.mode == LockScreenMode.setup) {
      if (_setupStep == 0) {
        setState(() {
          _firstEnteredPin = pin;
          _enteredPin = '';
          _setupStep = 1;
        });
      } else {
        if (pin == _firstEnteredPin) {
          await SecurityService.setPin(pin);
          if (_isBiometricsAvailable && mounted) {
            _askForBiometricsSetup();
          } else {
            _unlockSuccess();
          }
        } else {
          setState(() {
            _errorMessage = 'PIN kodları eşleşmedi! Tekrar deneyin.';
            _enteredPin = '';
            _firstEnteredPin = '';
            _setupStep = 0;
          });
        }
      }
    } else if (widget.mode == LockScreenMode.changePin) {
      if (_changeStep == 0) {
        final isValid = await SecurityService.verifyPin(pin);
        if (isValid) {
          setState(() {
            _enteredPin = '';
            _changeStep = 1;
          });
        } else {
          setState(() {
            _errorMessage = 'Mevcut PIN hatalı!';
            _enteredPin = '';
          });
        }
      } else if (_changeStep == 1) {
        setState(() {
          _firstEnteredPin = pin;
          _enteredPin = '';
          _changeStep = 2;
        });
      } else {
        if (pin == _firstEnteredPin) {
          await SecurityService.setPin(pin);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('PIN kodunuz başarıyla güncellendi.'),
              ),
            );
            Navigator.pop(context, true);
          }
        } else {
          setState(() {
            _errorMessage = 'Yeni PIN kodları eşleşmedi!';
            _enteredPin = '';
            _firstEnteredPin = '';
            _changeStep = 1;
          });
        }
      }
    }
  }

  void _askForBiometricsSetup() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => MatTransparentAlertDialog(
        title: Row(
          children: [
            Icon(
              Icons.fingerprint,
              color: Theme.of(context).colorScheme.primary,
              size: 28,
            ),
            const SizedBox(width: 8),
            const Text('Parmak İzi ile Giriş'),
          ],
        ),
        content: const Text(
          'Daha hızlı ve pratik giriş yapmak için parmak izinizi kullanmak ister misiniz?',
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              _unlockSuccess();
            },
            child: const Text('Şimdilik Hayır'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
            ),
            onPressed: () async {
              await SecurityService.setBiometricsEnabled(true);
              if (ctx.mounted) {
                Navigator.pop(ctx);
                _unlockSuccess();
              }
            },
            child: const Text(
              'Evet, Aç',
              style: TextStyle(color: Colors.white),
            ),
          ),
        ],
      ),
    );
  }

  void _unlockSuccess() {
    if (widget.onSuccess != null) {
      widget.onSuccess!();
    } else {
      Navigator.pop(context, true);
    }
  }

  String _getTitle() {
    if (widget.mode == LockScreenMode.unlock) {
      return 'Giriş Yapın';
    } else if (widget.mode == LockScreenMode.setup) {
      return _setupStep == 0 ? 'PIN Kodu Belirleyin' : 'PIN Kodunu Onaylayın';
    } else {
      if (_changeStep == 0) return 'Mevcut PIN Kodu';
      if (_changeStep == 1) return 'Yeni PIN Kodu';
      return 'Yeni PIN Kodunu Onaylayın';
    }
  }

  String _getSubtitle() {
    if (widget.mode == LockScreenMode.unlock) {
      return 'Notlarınıza erişmek için 4 haneli PIN kodunuzu girin';
    } else if (widget.mode == LockScreenMode.setup) {
      return _setupStep == 0
          ? 'Notlarınızı korumak için 4 haneli bir şifre seçin'
          : 'Doğrulamak için belirlediğiniz PIN kodunu tekrar girin';
    } else {
      if (_changeStep == 0) return 'Lütfen önce mevcut PIN kodunuzu girin';
      if (_changeStep == 1) {
        return 'Kullanmak istediğiniz yeni 4 haneli PIN kodunu girin';
      }
      return 'Yeni belirlediğiniz PIN kodunu tekrar girin';
    }
  }

  @override
  Widget build(BuildContext context) {
    final backgroundPath = _appBackgroundImagePath;
    final backgroundColor = Theme.of(context).scaffoldBackgroundColor;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: backgroundColor),
        if (backgroundPath != null)
          Opacity(
            opacity: _backgroundOpacity,
            child: NoteFileImage(
              path: backgroundPath,
              fit: switch (_backgroundFit) {
                'contain' => BoxFit.contain,
                'fill' => BoxFit.fill,
                _ => BoxFit.cover,
              },
              alignment: switch (_backgroundAlignment) {
                'top' => Alignment.topCenter,
                'bottom' => Alignment.bottomCenter,
                _ => Alignment.center,
              },
            ),
          ),
        Scaffold(
          backgroundColor: backgroundPath == null
              ? backgroundColor
              : Colors.transparent,
          appBar: widget.canCancel
              ? AppBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  leading: IconButton(
                    icon: Icon(
                      Icons.close,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                    onPressed: () => Navigator.pop(context, false),
                  ),
                )
              : null,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24.0,
                    vertical: 16.0,
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Spacer(),

                      // Üst İkon
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary
                              .withValues(alpha: 0.1),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.lock_outline_rounded,
                          size: 38,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Başlık & Açıklama
                      Text(
                        _getTitle(),
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _getSubtitle(),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 28),

                      // 4 Nokta (PIN Göstergesi)
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(4, (index) {
                          final isFilled = index < _enteredPin.length;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            margin: const EdgeInsets.symmetric(horizontal: 10),
                            width: isFilled ? 18 : 14,
                            height: isFilled ? 18 : 14,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isFilled
                                  ? Theme.of(context).colorScheme.primary
                                  : Theme.of(context)
                                        .colorScheme
                                        .outlineVariant,
                              border: isFilled
                                  ? Border.all(
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary
                                          .withValues(alpha: 0.65),
                                      width: 2,
                                    )
                                  : null,
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 16),

                      // Hata Mesajı
                      SizedBox(
                        height: 24,
                        child: _errorMessage.isNotEmpty
                            ? Text(
                                _errorMessage,
                                style: TextStyle(
                                  color: Colors.redAccent,
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              )
                            : null,
                      ),

                      const Spacer(),

                      // Tuş Takımı
                      _buildKeypad(),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildKeypad() {
    return Column(
      children: [
        for (var row = 0; row < 3; row++)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var col = 1; col <= 3; col++)
                  _buildKeypadButton(
                    (row * 3 + col).toString(),
                    onTap: () {
                      _onNumberTap(row * 3 + col);
                    },
                  ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8.0),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              // Parmak İzi Butonu (Biyometrik varsa göster)
              _isBiometricsAvailable &&
                      _isBiometricsEnabled &&
                      widget.mode == LockScreenMode.unlock
                  ? _buildIconButton(
                      Icons.fingerprint,
                      color: Theme.of(context).colorScheme.primary,
                      onTap: _authenticateBiometric,
                      tooltip: 'Parmak İzi ile Aç',
                    )
                  : const SizedBox(width: 72, height: 72),

              // 0 Tuşu
              _buildKeypadButton('0', onTap: () => _onNumberTap(0)),

              // Geri Silme Tuşu
              _buildIconButton(
                Icons.backspace_outlined,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                onTap: _onBackspace,
                tooltip: 'Sil',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildKeypadButton(String label, {required VoidCallback onTap}) {
    final colorScheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          // Sabit beyaz yerine tema yüzeyi: koyu temada koyu tuş +
          // açık rakam, açık temada beyaz tuş + koyu rakam.
          color: colorScheme.surface,
          shape: BoxShape.circle,
          border: Border.all(
            color: colorScheme.outlineVariant.withValues(
              alpha: isDark ? 0.8 : 0.5,
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 26,
            fontWeight: FontWeight.w600,
            color: colorScheme.onSurface,
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton(
    IconData icon, {
    required Color color,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final button = InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(40),
      child: Container(
        width: 72,
        height: 72,
        alignment: Alignment.center,
        child: Icon(icon, size: 28, color: color),
      ),
    );
    if (tooltip == null) return button;
    return Tooltip(message: tooltip, child: button);
  }
}
