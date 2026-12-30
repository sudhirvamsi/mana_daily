/// Payment apps whose notifications can be read, by package name. The same list
/// as moneyApps in BankInbox.kt. Any of them can be switched off.
const paymentApps = {
  'com.phonepe.app': 'PhonePe',
  'com.google.android.apps.nbu.paisa.user': 'Google Pay',
  'net.one97.paytm': 'Paytm',
  'in.org.npci.upiapp': 'BHIM',
  'in.amazon.mShop.android.shopping': 'Amazon Pay',
  'com.dreamplug.androidapp': 'CRED',
  'com.mobikwik_new': 'MobiKwik',
  'com.freecharge.android': 'Freecharge',
  'com.naviapp': 'Navi',
  'money.super.payments': 'super.money',
  'com.phonepe.app.business': 'PhonePe Business',
  'com.google.android.apps.nbu.paisa.merchant': 'Google Pay for Business',
  'com.paytm.business': 'Paytm for Business',
  'com.sbi.lotusintouch': 'YONO SBI',
  'com.sbi.SBIFreedomPlus': 'YONO Lite SBI',
  'com.snapwork.hdfc': 'HDFC Bank app',
  'com.csam.icici.bank.imobile': 'iMobile',
  'com.axis.mobile': 'Axis Mobile',
  'com.msf.kbank.mobile': 'Kotak app',
};

/// The name of a stored source: a package name, or how else a message arrived.
String sourceName(String source) =>
    paymentApps[source] ??
    switch (source) {
      'sms' => 'Bank SMS',
      'email' => 'Email',
      'shared' => 'Pasted or shared',
      _ => 'Unknown',
    };
