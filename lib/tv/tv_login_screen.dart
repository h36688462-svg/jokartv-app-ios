import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../widgets/tv_focus_wrapper.dart';
import 'tv_home_screen.dart';

class TVLoginScreen extends StatefulWidget {
  const TVLoginScreen({super.key});

  @override
  State<TVLoginScreen> createState() => _TVLoginScreenState();
}

class _TVLoginScreenState extends State<TVLoginScreen> {
  String _code = '';
  final FocusNode _firstKeyFocusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      FocusScope.of(context).requestFocus(_firstKeyFocusNode);
    });
  }

  @override
  void dispose() {
    _firstKeyFocusNode.dispose();
    super.dispose();
  }

  void _appendChar(String char) {
    setState(() {
      _code += char;
    });
  }

  void _backspace() {
    if (_code.isNotEmpty) {
      setState(() {
        _code = _code.substring(0, _code.length - 1);
      });
    }
  }

  void _clear() {
    setState(() {
      _code = '';
    });
  }

  void _submit() async {
    final code = _code.trim();
    if (code.isNotEmpty) {
      final auth = Provider.of<AuthProvider>(context, listen: false);
      await auth.loginWithCode(code);
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<dynamic>(builder: (_) => const TVHomeScreen()),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final keys = [
      ['1', '2', '3', '4', '5'],
      ['6', '7', '8', '9', '0'],
    ];

    return Scaffold(
      backgroundColor: const Color(0xFF0B0B0B),
      body: Center(
        child: Container(
          constraints: const BoxConstraints(maxWidth: 650, maxHeight: 600),
          padding: const EdgeInsets.all(40),
          decoration: BoxDecoration(
            color: const Color(0xFF141414),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Colors.white10),
            boxShadow: const [
              BoxShadow(
                color: Colors.black87,
                blurRadius: 30,
                spreadRadius: 10,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'JOKAR TV - STANDALONE TV EDITION',
                style: TextStyle(
                  color: Color(0xFFE50914),
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 2,
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Enter Activation Code using TV Remote D-Pad',
                style: TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(height: 30),

              // Code Display
              Container(
                width: double.infinity,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: const Color(0xFF1F1F1F),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF3B82F6), width: 2),
                ),
                child: Text(
                  _code.isEmpty ? '--- --- --- ---' : _code,
                  style: TextStyle(
                    color: _code.isEmpty ? Colors.grey : Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 4,
                  ),
                ),
              ),
              const SizedBox(height: 30),

              // Keypad Grid
              ...keys.asMap().entries.map((entry) {
                final rowIndex = entry.key;
                final row = entry.value;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: row.asMap().entries.map((charEntry) {
                      final charIndex = charEntry.key;
                      final char = charEntry.value;
                      final isFirst = (rowIndex == 0 && charIndex == 0);
                      return Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: SizedBox(
                          width: 70,
                          height: 55,
                          child: _buildKeyButton(
                            char,
                            () => _appendChar(char),
                            autofocus: isFirst,
                            focusNode: isFirst ? _firstKeyFocusNode : null,
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                );
              }),

              const SizedBox(height: 12),

              // Actions Row
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 110,
                    height: 55,
                    child: _buildKeyButton('⌫', _backspace, color: const Color(0xFF333333)),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 110,
                    height: 55,
                    child: _buildKeyButton('CLR', _clear, color: const Color(0xFF333333)),
                  ),
                  const SizedBox(width: 12),
                  SizedBox(
                    width: 130,
                    height: 55,
                    child: _buildKeyButton('SIGN IN', _submit, color: const Color(0xFFE50914)),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKeyButton(String label, VoidCallback onPressed, {bool autofocus = false, FocusNode? focusNode, Color color = const Color(0xFF1F1F1F)}) {
    return TvFocusWrapper(
      autofocus: autofocus,
      focusNode: focusNode,
      onTap: onPressed,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        alignment: Alignment.center,
        color: color,
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white,
            fontSize: label.length > 1 ? 14 : 20,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }
}
