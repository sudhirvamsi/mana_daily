/// Banks and lenders: the name shown, and how senders and messages write it.
/// Sender codes come first in each pattern, e.g. "VM-HDFCBK-S".
final List<(String, RegExp)> _banks = [
  for (final (name, pattern) in const [
    ('HDFC Bank', r'HDFCB[KN]|\bHDFC\b'),
    ('State Bank of India', r'SBI(INB|UPI|PSG|BNK|SMS|CRD)|CBSSBI|ATMSBI|\bSBI\b|State Bank of India'),
    ('ICICI Bank', r'ICICI[BT]|\bICICI\b'),
    ('Axis Bank', r'AXISB[KN]|AXISMR|\bAxis\b'),
    ('Kotak Mahindra Bank', r'KOTAKB|\bKotak\b'),
    ('Punjab National Bank', r'PNBSMS|\bPNB\b|Punjab National'),
    ('Bank of Baroda', r'BOBTXN|BOBSMS|BOBONE|\bBOB\b|Bank of Baroda'),
    ('Canara Bank', r'CANBNK|\bCanara\b'),
    ('Union Bank of India', r'UNIONB|UBOIBK|Union Bank'),
    ('Bank of India', r'BOIIND|\bBOI\b|Bank of India'),
    ('Indian Overseas Bank', r'IOBCHN|\bIOB\b|Indian Overseas'),
    ('Indian Bank', r'INDBNK|Indian Bank'),
    ('Central Bank of India', r'CENTBK|CBOIND|Central Bank'),
    ('UCO Bank', r'UCOBNK|\bUCO\b'),
    ('Bank of Maharashtra', r'MAHABK|Bank of Maharashtra'),
    ('IDFC FIRST Bank', r'IDFCFB|IDFCBK|\bIDFC\b'),
    ('IndusInd Bank', r'INDUSB|\bIndusInd\b'),
    ('YES Bank', r'YESBNK|\bYES ?Bank\b'),
    ('Federal Bank', r'FEDBNK|FEDFIB|Federal Bank'),
    ('IDBI Bank', r'IDBIBK|\bIDBI\b'),
    ('RBL Bank', r'RBLBNK|\bRBL\b'),
    ('AU Small Finance Bank', r'AUBANK|AU Small Finance|\bAU Bank\b'),
    ('Bandhan Bank', r'BDNSMS|\bBandhan\b'),
    ('Karur Vysya Bank', r'KVBANK|\bKVB\b|Karur Vysya'),
    ('City Union Bank', r'CUBANK|City Union'),
    ('South Indian Bank', r'SIBSMS|South Indian Bank'),
    ('Karnataka Bank', r'KBLBNK|Karnataka Bank'),
    ('Andhra Pradesh Grameena Bank', r'APGBNK|APGVB|Andhra Pra(desh|gathi) Grameena'),
    ('Telangana Grameena Bank', r'TGBANK|TGBHYD|Telangana Grameena'),
    ('India Post Payments Bank', r'IPBMSG|India Post Payments'),
    ('Airtel Payments Bank', r'AIRBNK|Airtel Payments'),
    ('Standard Chartered', r'SCBANK|Standard Chartered'),
    ('HSBC', r'HSBC'),
    ('DBS Bank', r'DBSBNK|\bDBS\b'),
  ])
    (name, RegExp(pattern, caseSensitive: false)),
];

final List<(String, RegExp)> _lenders = [
  for (final (name, pattern) in const [
    ('Bajaj Finance', r'BAJAJF|BFLOAN|Bajaj Fin'),
    ('HDB Financial', r'HDBFSL|HDB Fin'),
    ('Tata Capital', r'TATACP|Tata Capital'),
    ('Muthoot Finance', r'MUTHOT|Muthoot'),
    ('Manappuram', r'MANAPP|Manappuram'),
    ('LIC Housing Finance', r'LICHFL|LIC Housing'),
    ('Home Credit', r'HOMECR|Home Credit'),
    ('Shriram Finance', r'SHRIRM|Shriram'),
    ('Cholamandalam', r'CHOLAF|Chola'),
    ('Mahindra Finance', r'MMFSL|Mahindra Fin'),
    ('L&T Finance', r'LNTFIN|L ?& ?T Fin'),
    ('Aditya Birla Capital', r'ABCLTD|Aditya Birla'),
  ])
    (name, RegExp(pattern, caseSensitive: false)),
];

/// The bank mentioned first in [text], or null.
String? findBank(String text) => _first(_banks, text);
String? findLender(String text) => _first(_lenders, text) ?? _first(_banks, text);

String? _first(List<(String, RegExp)> list, String text) {
  String? best;
  var at = text.length;
  for (final (name, pattern) in list) {
    final m = pattern.firstMatch(text);
    if (m != null && m.start < at) {
      best = name;
      at = m.start;
    }
  }
  return best;
}

/// Makes "SBI", "sbi bank" and "State Bank of India" compare as equal.
String bankKey(String name) => (findBank(name) ?? name).trim().toLowerCase();
