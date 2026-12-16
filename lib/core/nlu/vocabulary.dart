/// Words that map speech to tiQ categories. Data, not logic: extend freely.
abstract final class Vocabulary {
  static const expenseCategories = <String, List<String>>{
    'Food': [
      'lunch',
      'dinner',
      'breakfast',
      'food',
      'snacks',
      'snack',
      'coffee',
      'tea',
      'chai',
      'swiggy',
      'zomato',
      'restaurant',
      'pizza',
      'burger',
      'biryani',
      'meal',
      'meals',
      'cafe',
      'juice',
      'dosa',
      'eating out',
    ],
    'Groceries': [
      'groceries',
      'grocery',
      'vegetables',
      'veggies',
      'milk',
      'fruits',
      'kirana',
      'bigbasket',
      'blinkit',
      'zepto',
      'instamart',
      'ration',
      'eggs',
      'bread',
      'rice',
      'atta',
      'dmart',
    ],
    'Travel': [
      'travel',
      'cab',
      'uber',
      'ola',
      'rapido',
      'auto',
      'bus',
      'train',
      'metro',
      'petrol',
      'diesel',
      'fuel',
      'flight',
      'taxi',
      'parking',
      'toll',
      'ticket',
      'tickets',
    ],
    'Rent': ['rent', 'house rent', 'pg', 'hostel'],
    'Shopping': [
      'shopping',
      'clothes',
      'shoes',
      'amazon',
      'flipkart',
      'myntra',
      'shirt',
      'jeans',
      'dress',
      'gift',
      'gifts',
      'gadget',
    ],
    'Health': [
      'medicine',
      'medicines',
      'doctor',
      'hospital',
      'pharmacy',
      'medical',
      'clinic',
      'tablets',
      'checkup',
      'dentist',
      'gym membership',
    ],
    'Entertainment': [
      'movie',
      'movies',
      'netflix',
      'prime',
      'hotstar',
      'spotify',
      'concert',
      'game',
      'games',
      'party',
      'outing',
    ],
    'Bills': [
      'bill',
      'bills',
      'electricity',
      'recharge',
      'wifi',
      'internet',
      'broadband',
      'phone bill',
      'mobile',
      'gas',
      'water bill',
      'emi',
      'insurance',
      'subscription',
      'dth',
    ],
    'Education': [
      'course',
      'courses',
      'book',
      'books',
      'fees',
      'fee',
      'tuition',
      'school',
      'college',
      'exam',
      'udemy',
      'stationery',
    ],
  };

  static const incomeCategories = <String, List<String>>{
    'Salary': ['salary', 'pay check', 'paycheck', 'stipend'],
    'Freelance': ['freelance', 'client', 'project payment', 'gig'],
    'Business': ['business', 'sales', 'shop'],
    'Refund': ['refund', 'cashback', 'reimbursement'],
  };

  static const paymentMethods = <String, List<String>>{
    'UPI': [
      'upi',
      'gpay',
      'google pay',
      'phonepe',
      'phone pe',
      'paytm',
      'bhim',
    ],
    'Cash': ['cash'],
    'Card': ['card', 'credit card', 'debit card'],
    'Net banking': [
      'net banking',
      'netbanking',
      'bank transfer',
      'neft',
      'imps',
    ],
  };

  /// Habit name → words that mean it.
  static const habits = <String, List<String>>{
    'Gym': ['gym', 'workout', 'work out', 'weights', 'exercise', 'exercised'],
    'Walk': ['walk', 'walking', 'steps'],
    'Run': ['run', 'running', 'jog', 'jogging'],
    'Reading': ['reading', 'read', 'book'],
    'Meditation': ['meditation', 'meditate', 'meditated'],
    'Yoga': ['yoga'],
    'Water': ['water', 'glasses of water'],
    'Learning': ['learning', 'study', 'studied', 'studying', 'practice'],
  };

  /// First category whose word appears in [text] (whole words, longest first).
  static String? match(Map<String, List<String>> table, String text) {
    final entries = [
      for (final e in table.entries)
        for (final w in e.value) (category: e.key, word: w),
    ]..sort((a, b) => b.word.length.compareTo(a.word.length));
    for (final e in entries) {
      if (RegExp('\\b${RegExp.escape(e.word)}\\b').hasMatch(text)) {
        return e.category;
      }
    }
    return null;
  }
}
