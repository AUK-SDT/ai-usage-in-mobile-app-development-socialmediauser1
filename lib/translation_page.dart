import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;

class TranslationPage extends StatefulWidget {
  const TranslationPage({super.key});

  @override
  State<TranslationPage> createState() => _TranslationPageState();
}

class _TranslationPageState extends State<TranslationPage> {
  final _inputController = TextEditingController();
  String _targetLanguage = 'Spanish';
  String _translatedText = '';
  bool _isLoading = false;
  String? _error;
  String? _detectedLanguage;
  bool _isDetecting = false;
  Timer? _debounce;

  static const _languages = [
    'Spanish',
    'French',
    'German',
    'Japanese',
    'Chinese',
    'Arabic',
    'Russian',
    'Portuguese',
    'Italian',
    'Korean',
    'Hindi',
    'Turkish',
  ];

  void _onTextChanged(String value) {
    final text = value.trim();
    _debounce?.cancel();
    if (text.isEmpty) {
      setState(() { _detectedLanguage = null; _isDetecting = false; });
      return;
    }
    setState(() => _isDetecting = true);
    _debounce = Timer(const Duration(milliseconds: 700), () => _detectLanguage(text));
  }

  Future<void> _detectLanguage(String text) async {
    final apiKey = dotenv.env['OPENROUTER_API_KEY'] ?? '';
    final model = dotenv.env['OPENROUTER_MODEL'] ?? 'openrouter/owl-alpha';
    if (apiKey.isEmpty || apiKey == 'your-key-here') {
      setState(() => _isDetecting = false);
      return;
    }
    try {
      final response = await http.post(
        Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode({
          'model': model,
          'max_tokens': 20,
          'messages': [
            {
              'role': 'user',
              'content':
                  'What language is this text written in? '
                  'Reply with only the language name in English, nothing else:\n\n$text',
            }
          ],
        }),
      );
      if (!mounted) return;
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List<dynamic>;
        final lang = (choices[0]['message']['content'] as String).trim();
        setState(() { _detectedLanguage = lang; _isDetecting = false; });
      } else {
        setState(() => _isDetecting = false);
      }
    } catch (_) {
      if (mounted) setState(() => _isDetecting = false);
    }
  }

  Future<void> _translate() async {
    final text = _inputController.text.trim();
    final apiKey = dotenv.env['OPENROUTER_API_KEY'] ?? '';
    final model = dotenv.env['OPENROUTER_MODEL'] ?? 'openrouter/owl-alpha';

    if (text.isEmpty) {
      setState(() => _error = 'Please enter some text to translate.');
      return;
    }
    if (apiKey.isEmpty || apiKey == 'your-key-here') {
      setState(() => _error = 'Add your OpenRouter API key to the .env file.');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _translatedText = '';
    });

    try {
      final response = await http.post(
        Uri.parse('https://openrouter.ai/api/v1/chat/completions'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $apiKey',
        },
        body: jsonEncode({
          'model': model,
          'messages': [
            {
              'role': 'user',
              'content':
                  'Translate the following text'
                  '${_detectedLanguage != null ? " from $_detectedLanguage" : ""}'
                  ' to $_targetLanguage. '
                  'Return only the translation, no explanations:\n\n$text',
            }
          ],
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final choices = data['choices'] as List<dynamic>;
        setState(() => _translatedText =
            choices[0]['message']['content'] as String);
      } else {
        final err = jsonDecode(response.body) as Map<String, dynamic>;
        final msg = (err['error'] as Map<String, dynamic>?)?['message']
            ?? 'Translation failed (${response.statusCode}).';
        setState(() => _error = msg);
      }
    } catch (e) {
      setState(() => _error = 'Network error: $e');
    } finally {
      setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      appBar: AppBar(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        title: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.translate, size: 22),
            SizedBox(width: 8),
            Text('AI Translator'),
          ],
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _InputCard(
              controller: _inputController,
              targetLanguage: _targetLanguage,
              languages: _languages,
              onLanguageChanged: (lang) =>
                  setState(() => _targetLanguage = lang!),
              onTextChanged: _onTextChanged,
              detectedLanguage: _detectedLanguage,
              isDetecting: _isDetecting,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isLoading ? null : _translate,
              icon: _isLoading
                  ? SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: scheme.onPrimary,
                      ),
                    )
                  : const Icon(Icons.auto_awesome),
              label: Text(_isLoading ? 'Translating…' : 'Translate'),
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                textStyle: const TextStyle(fontSize: 16),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _ErrorBanner(message: _error!),
            ],
            if (_translatedText.isNotEmpty) ...[
              const SizedBox(height: 12),
              _ResultCard(
                language: _targetLanguage,
                text: _translatedText,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InputCard extends StatelessWidget {
  const _InputCard({
    required this.controller,
    required this.targetLanguage,
    required this.languages,
    required this.onLanguageChanged,
    required this.onTextChanged,
    this.detectedLanguage,
    this.isDetecting = false,
  });

  final TextEditingController controller;
  final String targetLanguage;
  final List<String> languages;
  final ValueChanged<String?> onLanguageChanged;
  final ValueChanged<String> onTextChanged;
  final String? detectedLanguage;
  final bool isDetecting;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: _buildSourceLabel(context)),
                const Text('→  '),
                DropdownButton<String>(
                  value: targetLanguage,
                  isDense: true,
                  items: languages
                      .map((l) => DropdownMenuItem(value: l, child: Text(l)))
                      .toList(),
                  onChanged: onLanguageChanged,
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              maxLines: 4,
              maxLength: 500,
              onChanged: onTextChanged,
              decoration: const InputDecoration(
                hintText: 'Enter text here…',
                border: OutlineInputBorder(),
                alignLabelWithHint: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSourceLabel(BuildContext context) {
    if (isDetecting) {
      return const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(strokeWidth: 1.5),
          ),
          SizedBox(width: 6),
          Text('Detecting…', style: TextStyle(fontSize: 13)),
        ],
      );
    }
    if (detectedLanguage != null) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.language, size: 15),
          const SizedBox(width: 4),
          Text(
            detectedLanguage!,
            style: Theme.of(context)
                .textTheme
                .labelLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
        ],
      );
    }
    return Text(
      'Text to translate',
      style: Theme.of(context).textTheme.labelLarge,
    );
  }
}

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: scheme.onErrorContainer, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.language, required this.text});
  final String language;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.check_circle_outline,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 6),
                Text(
                  language,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: scheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                IconButton(
                  icon: const Icon(Icons.copy, size: 18),
                  tooltip: 'Copy',
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: text));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied to clipboard'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
            const Divider(),
            SelectableText(
              text,
              style: const TextStyle(fontSize: 16, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
