class Flashcard {
  final String front;
  final String back;
  final String concept;

  const Flashcard({
    required this.front,
    required this.back,
    this.concept = 'General',
  });

  factory Flashcard.fromJson(Map<String, dynamic> json) {
    return Flashcard(
      front: json['front']?.toString().trim() ?? '',
      back: json['back']?.toString().trim() ?? '',
      concept: json['concept']?.toString().trim().isNotEmpty == true
          ? json['concept'].toString().trim()
          : 'General',
    );
  }
}
