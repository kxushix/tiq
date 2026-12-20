# Design findings chosen for plans

**4. Add haptic feedback to key moments**

The app feels flat when taps and results happen in silence. A subtle haptic vibration on a tab switch, a successful submit or an error makes the app feel responsive in the hand.

Link: https://flutterpro.design/details/md/haptic-feedback

**11. Limit text scaling so layouts don't break**

Some users increase their device's text size for accessibility, and at high scales layouts overflow and break. After the fix, run the app at the capped scale yourself to confirm nothing breaks.

Link: https://flutterpro.design/details/md/text-scale-factor

**12. Strip Material tap effects from custom designs**

Material widgets ripple and glow on tap by default, and in an app with a custom design language those effects clash with it.

Link: https://flutterpro.design/details/md/strip-material-tap-effects

**15. Make bottom sheets smooth and draggable**

Material's `showModalBottomSheet` opens and closes with a mechanical, soulless motion. Bottom sheets should respond to drags smoothly.

Link: https://flutterpro.design/details/md/smooth-draggable-bottom-sheets
