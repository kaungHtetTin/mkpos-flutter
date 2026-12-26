// Auth copy follows the existing Capacitor English/Myanmar switch.
import '../../core/l10n/mk_locale.dart';

class AuthCopy {
  final bool myanmar;
  const AuthCopy(this.myanmar);
  String call(String english) =>
      myanmar ? _my[english] ?? myanmarText(english) : english;
  static const _my = {
    'Login': 'ဝင်ရောက်ရန်',
    'Create account': 'အကောင့်ဖန်တီးရန်',
    'Welcome back': 'ပြန်လည်ကြိုဆိုပါသည်',
    'Sign in to manage your shop': 'ဆိုင်ကိုစီမံရန် ဝင်ရောက်ပါ',
    'Simple POS for Everyday Business': 'နေ့စဉ်လုပ်ငန်းအတွက် ရိုးရှင်းသော POS',
    'Business name': 'လုပ်ငန်းအမည်',
    'Owner name': 'ပိုင်ရှင်အမည်',
    'Email': 'အီးမေးလ်',
    'Password': 'စကားဝှက်',
    'Confirm password': 'စကားဝှက် အတည်ပြုရန်',
    'Remember me': 'ဝင်ရောက်မှုကို မှတ်ထားမည်',
    'Forgot password?': 'စကားဝှက် မေ့နေပါသလား။',
    'Forgot password': 'စကားဝှက် မေ့နေပါသလား',
    'Back to login': 'ဝင်ရောက်ရန်စာမျက်နှာသို့ ပြန်မည်',
    "Don't have an account?": 'အကောင့်မရှိသေးဘူးလား။',
    'Already have an account?': 'အကောင့်ရှိပြီးသားလား။',
    'or': 'သို့မဟုတ်',
    'Signing in...': 'ဝင်ရောက်နေသည်...',
    'Creating account...': 'အကောင့်ဖန်တီးနေသည်...',
    'Checking your session...': 'ဝင်ရောက်မှုကို စစ်ဆေးနေသည်...',
    'Must be at least 8 characters': 'အနည်းဆုံး စာလုံး ၈ လုံးရှိရမည်',
    'This field is required.': 'ဤအချက်အလက်ကို ဖြည့်ပါ။',
    'Enter a valid email address.': 'မှန်ကန်သော အီးမေးလ်လိပ်စာ ထည့်ပါ။',
    'Use no more than 255 characters.': 'စာလုံး ၂၅၅ လုံးထက် မပိုရပါ။',
    'Passwords do not match.': 'စကားဝှက်များ မတူညီပါ။',
    'Show password': 'စကားဝှက်ပြရန်',
    'Hide password': 'စကားဝှက်ဖျောက်ရန်',
    'Retry': 'ပြန်လည်ကြိုးစားမည်',
    'Sign out': 'ထွက်ရန်',
    'Your account': 'သင့်အကောင့်',
    'Business': 'လုပ်ငန်း',
    'Role': 'အခန်းကဏ္ဍ',
    'Refresh account': 'အကောင့် ပြန်လည်စစ်ဆေးရန်',
    'Send reset code': 'အတည်ပြုကုဒ် ပို့ရန်',
    'Reset password': 'စကားဝှက် ပြန်သတ်မှတ်ရန်',
    'Reset code': 'အတည်ပြုကုဒ်',
    'New password': 'စကားဝှက်အသစ်',
    'Use a different email': 'အခြားအီးမေးလ်ကို အသုံးပြုရန်',
    'Resend code': 'ကုဒ် ပြန်ပို့ရန်',
    'Sending...': 'ပို့နေသည်...',
    'Saving...': 'သိမ်းနေသည်...',
    'Enter the 6-digit code.': 'ဂဏန်း ၆ လုံးပါ ကုဒ်ကို ထည့်ပါ။',
    'Use no more than 128 characters.': 'စာလုံး ၁၂၈ လုံးထက် မပိုရပါ။',
    'Enter your business owner email to receive a reset code.':
        'အတည်ပြုကုဒ်ရယူရန် လုပ်ငန်းပိုင်ရှင်၏ အီးမေးလ်ကို ထည့်ပါ။',
    'Check your email. The reset code expires after 10 minutes.': 'အီးမေးလ်ကို စစ်ဆေးပါ။ အတည်ပြုကုဒ်သည် ၁၀ မိနစ်အကြာတွင် သက်တမ်းကုန်ပါမည်။',
    'Password updated. Sign in with your new password.':
        'စကားဝှက် ပြောင်းလဲပြီးပါပြီ။ စကားဝှက်အသစ်ဖြင့် ဝင်ရောက်ပါ။',
    'Your session has expired. Please sign in again.':
        'ဝင်ရောက်မှု သက်တမ်းကုန်သွားပါပြီ။ ပြန်လည်ဝင်ရောက်ပါ။',
    'Signed in successfully. Business screens will be added in the next phases.': 'ဝင်ရောက်မှု အောင်မြင်ပါသည်။ လုပ်ငန်းစာမျက်နှာများကို နောက်အဆင့်များတွင် ထည့်သွင်းပါမည်။',
  };
}

String? requiredValue(String? value, AuthCopy t, {int? max}) {
  if (value == null || value.trim().isEmpty) {
    return t('This field is required.');
  }
  if (max != null && value.runes.length > max) {
    return t('Use no more than $max characters.');
  }
  return null;
}

String? emailError(String? value, AuthCopy t) {
  final required = requiredValue(value, t, max: 255);
  if (required != null) return required;
  if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value!.trim())) {
    return t('Enter a valid email address.');
  }
  return null;
}

String? newPasswordError(String? value, AuthCopy t, {int? max}) {
  if (value == null || value.isEmpty) return t('This field is required.');
  if (value.runes.length < 8) return t('Must be at least 8 characters');
  if (max != null && value.runes.length > max) {
    return t('Use no more than $max characters.');
  }
  return null;
}
