import 'package:flutter/material.dart';

import '../theme.dart';

/// Privacy Policy — shown from Settings → About → View Privacy Policy.
///
/// Mirrors app/PRIVACY-POLICY.md. Plain English, no legal filler:
/// what the app stores, what it sends, and what it never touches.
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const String _body = '''
ZoneSight AI by Omnix Global — Privacy Policy
Effective: 29 November 2026

1. Who we are
ZoneSight AI is a desktop trading-analysis app by Omnix Global. It runs on your own Windows computer. There is no ZoneSight account, no sign-in, and no cloud account for the app itself.
Age 18+. ZoneSight AI is intended for users aged 18 and over. It is not directed at children, and it does not collect data from children. There is no account and no sign-up: the app never asks for your name, email address, date of birth or any other personal details.

2. What the app stores on your device — and nowhere else
• The AI models. ZoneSight's AI engines — a chart-reading vision model and ZoneSight's own trained model — are stored on your device and run locally. They need no account and no API key, and there are no AI credentials stored anywhere.
• Your settings. Risk limits, account balance and the demo/live flag are stored locally on your device.
• Your journal and audit log. Saved trade verdicts, demo trades and decision logs are stored locally on your device only.
• Nothing else is stored. The app has no database, no cloud sync and no backup of your data anywhere.

3. What the app sends — and only when you ask it to
• Chart analysis — processed locally, never sent anywhere. When you press Analyse, your chart image and the prompt text (the symbol and timeframe, the live price, and a few course-rule passages) are processed by the AI vision model running on your own device. The image and the text never leave your computer: ZoneSight uses no cloud AI service, and no third party ever sees your charts.
• Ask AI and research briefs — also local. Your questions and the brief inputs (price context and course passages) are processed by ZoneSight's own model, likewise running on your device. They are never sent to a third-party AI service.
• Live market prices. The Terminal fetches public price data from Binance's public API (api.binance.com). No account, key or personal data is sent with these requests.
• Nothing else leaves your device. The app sends no telemetry, no analytics, no crash reports and no advertising data to Omnix Global or anyone else.

4. Broker passwords — the app never sees them
In Browser Trading you sign in to your own broker inside the embedded browser yourself. The app never asks for, sees, transmits or stores your broker password. Your login lives only in that browser session.

5. Data isolation
The app is a single-user desktop app. Your journal and settings live in your own Windows user profile. Another Windows user on the same computer cannot see your data, and no other ZoneSight user can ever see it either — there is no shared server holding anyone's data.

6. Deleting your data
• Delete entries in the Journal removes them from the device.
• Uninstalling the app removes the app; your Windows user-profile data for the app can be removed with it.

7. No guarantee
ZoneSight AI gives analysis, not financial advice. Its calls — including any trade it suggests — can be wrong. Nothing in the app promises profit or a win rate, and past results do not predict future results. Trading involves risk, including losing money. Demo mode is the default; live trading stays locked until you explicitly unlock it, and you are responsible for every trade you place.

8. Changes
If this policy changes, the new version ships with the next app update and the effective date above is updated.

9. Contact
Omnix Global — for questions about this policy, contact us through the same channel you used to get the app.
''';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Privacy Policy'),
        backgroundColor: ZsColors.panel,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ZsPanel(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const ZsCaps('Legal • Local Processing',
                      color: ZsColors.gold),
                  const SizedBox(height: 6),
                  const Text('Privacy Policy', style: ZsText.headlineMd),
                  const SizedBox(height: 4),
                  const Text(
                    'ZoneSight AI by Omnix Global',
                    style: TextStyle(color: ZsColors.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 16),
                  const SelectableText(
                    _body,
                    style: TextStyle(fontSize: 14, height: 1.55),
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
