import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/flashcard.dart';
import '../themes/app_theme.dart';
import '../themes/theme_aware_state.dart';
import '../themes/theme_controller.dart';

class FlashcardScreen extends StatefulWidget {
  final List<Flashcard> cards;
  final String? documentName;

  const FlashcardScreen({
    super.key,
    required this.cards,
    this.documentName,
  });

  @override
  State<FlashcardScreen> createState() => _FlashcardScreenState();
}

class _FlashcardScreenState extends State<FlashcardScreen>
    with SingleTickerProviderStateMixin, ThemeAwareState<FlashcardScreen> {
  int current = 0;
  bool showingAnswer = false;

  late AnimationController _flipController;

  @override
  void initState() {
    super.initState();

    _flipController = AnimationController(
      duration: const Duration(milliseconds: 550),
      vsync: this,
    );
  }

  @override
  void dispose() {
    _flipController.dispose();
    super.dispose();
  }

  void flipCard() {
    if (showingAnswer) {
      _flipController.reverse();
    } else {
      _flipController.forward();
    }

    setState(() {
      showingAnswer = !showingAnswer;
    });
  }

  void nextCard() {
    if (current >= widget.cards.length - 1) {
      setState(() {
        current = 0;
        showingAnswer = false;
      });

      _flipController.reset();
      return;
    }

    setState(() {
      current++;
      showingAnswer = false;
    });

    _flipController.reset();
  }

  void previousCard() {
    if (current == 0) return;

    setState(() {
      current--;
      showingAnswer = false;
    });

    _flipController.reset();
  }

  Widget _buildCardFace({
    required bool isBack,
    required Flashcard card,
    required bool isPhone,
  }) {
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Container(
      decoration: BoxDecoration(
        color: colors.cardFaceBackground,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.cardFaceBorder,
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Colors.black45,
            blurRadius: 18,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Padding(
        padding: EdgeInsets.all(isPhone ? 28 : 50),
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: 300,
          ),
          child: Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Chip(
                  avatar: Icon(
                    Icons.psychology,
                    size: 18,
                    color: colors.textPrimary,
                  ),
                  label: Text(
                    card.concept,
                    style: TextStyle(
                      color: colors.textPrimary,
                    ),
                  ),
                  backgroundColor: colors.chipBackground,
                ),

                const SizedBox(height: 28),

                Text(
                  isBack ? 'ANSWER' : 'QUESTION',
                  style: TextStyle(
                    color: colors.accentSoft,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 1.5,
                    fontSize: 15,
                  ),
                ),

                const SizedBox(height: 14),

                Text(
                  isBack ? card.back : card.front,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: colors.textPrimary,
                    fontSize: isPhone ? 22 : 28,
                    height: 1.4,
                    fontWeight: FontWeight.w600,
                  ),
                ),

                const SizedBox(height: 26),

                Text(
                  isBack
                      ? 'Tap to see the question'
                      : 'Tap the card to flip',
                  style: TextStyle(
                    color: colors.hintText,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFlipCard(
    Flashcard card,
    bool isPhone,
  ) {
    return GestureDetector(
      onTap: flipCard,
      child: AnimatedBuilder(
        animation: _flipController,
        builder: (context, child) {
          final angle =
              _flipController.value * math.pi;

          final isShowingBack = angle > math.pi / 2;

          // When showing the back, rotate the back face
          // an additional 180 degrees so the text stays
          // perfectly readable instead of appearing mirrored.
          final displayAngle = isShowingBack
              ? angle + math.pi
              : angle;

          final transform = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateY(displayAngle);

          return Transform(
            alignment: Alignment.center,
            transform: transform,
            child: isShowingBack
                ? _buildCardFace(
                    isBack: true,
                    card: card,
                    isPhone: isPhone,
                  )
                : _buildCardFace(
                    isBack: false,
                    card: card,
                    isPhone: isPhone,
                  ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final card = widget.cards[current];
    final colors = AppColors.of(ThemeController.instance.isDark);

    return Scaffold(
      appBar: AppBar(
        title: const Text('🃏 Flashcards'),
        centerTitle: true,
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isPhone = constraints.maxWidth < 600;

          return Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(
                isPhone ? 16 : 30,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 850,
                ),
                child: Column(
                  children: [
                    Text(
                      widget.documentName ??
                          'Study Material',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: colors.textMuted,
                        fontSize: 15,
                      ),
                    ),

                    const SizedBox(height: 8),

                    Text(
                      'Card ${current + 1} of ${widget.cards.length}',
                      style: TextStyle(
                        color: colors.textPrimary,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),

                    const SizedBox(height: 18),

                    LinearProgressIndicator(
                      value:
                          (current + 1) /
                          widget.cards.length,
                      minHeight: 8,
                      borderRadius:
                          BorderRadius.circular(8),
                    ),

                    const SizedBox(height: 24),

                    SizedBox(
                      width: double.infinity,
                      child: _buildFlipCard(
                        card,
                        isPhone,
                      ),
                    ),

                    const SizedBox(height: 20),

                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed:
                                current == 0
                                    ? null
                                    : previousCard,
                            icon: const Icon(
                              Icons.arrow_back,
                            ),
                            label: const Text(
                              'Previous',
                            ),
                          ),
                        ),

                        const SizedBox(width: 12),

                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: nextCard,
                            icon: Icon(
                              current ==
                                      widget.cards.length -
                                          1
                                  ? Icons.replay
                                  : Icons.arrow_forward,
                            ),
                            label: Text(
                              current ==
                                      widget.cards.length -
                                          1
                                  ? 'Restart'
                                  : 'Next',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}