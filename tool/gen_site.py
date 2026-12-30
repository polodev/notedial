"""Writes the website pages in docs/ (served by GitHub Pages).

Usage: python3 tool/gen_site.py
"""
REPO = 'https://github.com/polodev/notedial'
DATE = 'December 30, 2026'
EMAIL = 'support@englishing.app'

def page(file, title, description, body):
    with open(f'docs/{file}', 'w') as f:
        f.write(f'''<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{description}">
<link rel="icon" href="icon.png">
<link rel="stylesheet" href="style.css">
</head>
<body>
<header>
  <a class="name" href="./"><img src="icon.png" width="32" height="32" alt="">NoteDial</a>
  <a href="privacy.html">Privacy</a>
  <a href="terms.html">Terms</a>
  <a href="{REPO}">Code</a>
</header>
<main>
{body.strip()}
</main>
<footer>NoteDial is free. No ads, no purchases, no account. Questions: <a href="mailto:{EMAIL}">{EMAIL}</a>. <a href="child-safety.html">Child safety</a></footer>
</body>
</html>
''')

page('index.html', 'NoteDial: dialer with notes and chat buttons',
     'Free Android dialer and call log. Keep notes on people and calls, and open a chat from any call.', '''
<h1>Your calls, with notes and chat</h1>
<p>NoteDial is a free Android dialer and call log. Write down what a call was about, and open a
WhatsApp chat with any number without saving it first.</p>
<div class="shots">
  <img src="home.png" width="1080" height="1920" alt="Recent calls with chat and call buttons">
  <img src="person.png" width="1080" height="1920" alt="One number with its notes and call log">
  <img src="keypad.png" width="1080" height="1920" alt="Keypad finding a contact by name">
</div>
<div class="card">
<h2>What it does</h2>
<ul>
  <li>Makes and answers calls as your phone app</li>
  <li>Call log, contacts, favorites and keypad</li>
  <li>Notes on a person or on a single call, all searchable in one place</li>
  <li>Export your notes to a file and import them on a new phone</li>
  <li>Buttons for WhatsApp, WhatsApp Business, Telegram and Viber that open the chat</li>
  <li>Buttons for imo, WeChat and LINE that copy the number and open the app</li>
  <li>Mark numbers as spam and filter them out</li>
</ul>
<h2>Free and private</h2>
<p>NoteDial is free and will stay free. It has no ads, no purchases and no account. It has no
internet access, so it cannot send your calls, contacts or notes to anyone.
Read the <a href="privacy.html">privacy policy</a>.</p>
</div>
''')

page('privacy.html', 'NoteDial privacy policy',
     'What NoteDial reads on your phone, why, and where it is kept.', f'''
<h1>Privacy policy</h1>
<p>Effective {DATE}. This policy covers the NoteDial app for Android, published by
ENGLISHING.APP (the developer).</p>
<div class="card">
<h2>In short</h2>
<p>NoteDial does not collect, sell or share your data. The developer never receives any of it.
The app has no internet permission, no ads, no analytics and no account.</p>

<h2>Your phone app</h2>
<p>NoteDial asks to be your phone's default phone app. It then shows your incoming and ongoing calls,
and Android gives it the access below. It asks for your call log and contacts only for these
features. If you choose another phone app, NoteDial stops reading your call log.</p>

<h2>What the app reads, and why</h2>
<div class="scroll"><table>
<tr><th>Access</th><th>Why</th></tr>
<tr><td>Call log</td><td>To show your recent calls, and the calls with each number</td></tr>
<tr><td>Contacts</td><td>To show names, photos and favorites, and to search</td></tr>
<tr><td>Phone</td><td>To place, answer and end calls, and to show which SIM a call used</td></tr>
<tr><td>Notifications and full screen</td><td>To show an incoming call, also when the phone is locked</td></tr>
</table></div>
<p>This information is read on your phone when you open the app or have a call. NoteDial does not record
calls or listen to them. NoteDial does not keep its own
copy of your call log or contacts. Android's call log permission also allows changing the log;
NoteDial does not change or delete your calls.</p>

<h2>What the app stores</h2>
<p>Your notes, the favorites and spam marks you set, the phone numbers and call times they belong
to, and your settings. They are kept in the app's private storage on your phone.</p>
<p>If Android backup is turned on for your phone, Android may include this data in your own Google
backup. That is handled by Google under your Google account, and the developer cannot see it.</p>

<h2>When you export notes</h2>
<p>Export notes saves your notes, with their phone numbers and call times, in a file at the place you
choose. The file is not encrypted, so anyone who can open it can read it. If you choose a cloud
drive, that service's privacy policy applies. Import notes reads only the file you pick.</p>

<h2>When you open another app</h2>
<p>When you tap a chat button, that number is passed to the chat app you chose. For imo, WeChat and
LINE, the number is copied to your clipboard instead. When you place a call, the number goes to your
phone's calling service. Those apps and services follow their own privacy policies.</p>

<h2>Deleting your data</h2>
<p>Delete any note in the app. To remove everything, uninstall NoteDial or clear its storage in
Android Settings, and delete any files you exported. Copies in your Google backup are managed in your Google account. You can also take
back any permission in Android Settings at any time.</p>

<h2>Security</h2>
<p>Android keeps the app's storage separate from other apps. Anyone who can unlock your phone can
read your notes, so use a screen lock.</p>

<h2>Children</h2>
<p>NoteDial is not directed at children and does not collect data from anyone, including children.</p>

<h2>Changes</h2>
<p>If this policy changes, the new version will be posted here with a new date.
<a href="{REPO}/commits/main/docs/privacy.html">Past versions</a> are public.</p>

<h2>Contact</h2>
<p>For privacy questions, write to <a href="mailto:{EMAIL}">{EMAIL}</a>.</p>
</div>
''')

page('terms.html', 'NoteDial terms of service', 'The terms for using the NoteDial app.', f'''
<h1>Terms of service</h1>
<p>Effective {DATE}. By using NoteDial you agree to these terms.</p>
<div class="card">
<h2>Free</h2>
<p>NoteDial is free and will stay free. There are no ads, purchases or subscriptions. Your phone
company may still charge you for calls.</p>

<h2>Emergency calls</h2>
<p>NoteDial hands emergency calls to Android like any other call, but it cannot promise that they
connect. If a call does not go through, use the Emergency button on your phone's lock screen.</p>

<h2>Using it</h2>
<p>Use NoteDial lawfully, and respect the privacy of the people you write notes about. Do not use it
to harass anyone.</p>

<h2>Your notes</h2>
<p>Your notes belong to you and stay on your phone. The developer has no copy and cannot recover
them if they are lost. Use Export notes to keep your own copy.</p>

<h2>Other apps</h2>
<p>NoteDial can open WhatsApp, WhatsApp Business, Telegram, imo, WeChat, Viber and LINE. It is not
made by, connected with or endorsed by them. Their names belong to their owners, their own terms
apply, and they may change in ways that stop a button from working.</p>

<h2>No warranty</h2>
<p>NoteDial is provided as is, without warranties of any kind. As far as the law allows, the
developer is not liable for loss or damage from using it, including missed calls or lost notes.</p>

<h2>Changes</h2>
<p>If these terms change, the new version will be posted here with a new date.</p>

<h2>Contact</h2>
<p>Write to <a href="mailto:{EMAIL}">{EMAIL}</a>.</p>
</div>
''')

page('child-safety.html', 'NoteDial child safety standards',
     'NoteDial standards against child sexual abuse and exploitation.', f'''
<h1>Child safety standards</h1>
<p>Effective {DATE}. These standards cover the NoteDial app for Android, published by
ENGLISHING.APP.</p>
<div class="card">
<h2>Our rule</h2>
<p>Child sexual abuse and exploitation (CSAE) is strictly prohibited. Nobody may use NoteDial to
groom, sexually extort, traffic or otherwise harm a child, or in connection with child sexual abuse
material (CSAM).</p>

<h2>What NoteDial can and cannot do</h2>
<p>NoteDial is a phone dialer with private notes. It has no accounts, profiles, public content,
messaging or file sharing of its own, and no internet access. Notes stay on the user's phone, so the
developer cannot see them. Chat buttons open other apps, which have their own safety rules and
reporting tools.</p>

<h2>How to report a concern</h2>
<p>In the app, open Settings and tap Contact us or report a concern, or write to
<a href="mailto:{EMAIL}">{EMAIL}</a>. Please do not send images or videos of abuse. If a child is in
danger, call your local emergency number first.</p>

<h2>What we do</h2>
<p>We review reports of child safety concerns about NoteDial and act on what is in our control. If we
learn of CSAM, we report it to the National Center for Missing &amp; Exploited Children or the
relevant authority, and we follow child safety laws.</p>

<h2>Contact</h2>
<p>Our contact for child safety is <a href="mailto:{EMAIL}">{EMAIL}</a>.</p>
</div>
''')
