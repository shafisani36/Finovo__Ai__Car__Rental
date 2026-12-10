import 'package:material_ui/material_ui.dart';
import 'package:rental_car/app/theme/app_theme.dart';
import 'package:rental_car/core/network/api_client.dart';
import 'package:rental_car/features/home/presentation/screens/home_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  String? startupError;
  try {
    await _initializeStartup();
  } catch (error) {
    startupError = _startupErrorMessage(error);
  }
  runApp(RentalCar(startupError: startupError));
}

Future<void> _initializeStartup() async {
  await apiClient.restoreSession().timeout(const Duration(seconds: 5));
}

String _startupErrorMessage(Object error) {
  if (error is BackendUrlNotConfiguredException) return error.toString();
  return 'Startup failed: $error';
}

class RentalCar extends StatefulWidget {
  const RentalCar({super.key, this.startupError, this.onRetry});

  final String? startupError;
  final Future<void> Function()? onRetry;

  @override
  State<RentalCar> createState() => _RentalCarState();
}

class _RentalCarState extends State<RentalCar> {
  late String? _startupError = widget.startupError;
  bool _isRetrying = false;

  Future<void> _retryStartup() async {
    setState(() => _isRetrying = true);
    try {
      await (widget.onRetry ?? _initializeStartup)();
      if (mounted) setState(() => _startupError = null);
    } catch (error) {
      if (mounted) setState(() => _startupError = _startupErrorMessage(error));
    } finally {
      if (mounted) setState(() => _isRetrying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'AI Rental Car',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: _startupError == null
          ? const HomeScreen()
          : Scaffold(
              body: SafeArea(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.error_outline, size: 48),
                        const SizedBox(height: 16),
                        Text(
                          'Unable to start the app',
                          style: Theme.of(context).textTheme.titleLarge,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                        Text(_startupError!, textAlign: TextAlign.center),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: _isRetrying ? null : _retryStartup,
                          child: Text(_isRetrying ? 'Retrying...' : 'Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
