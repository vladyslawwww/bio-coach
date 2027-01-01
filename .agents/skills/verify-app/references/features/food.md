# Food

Launch with `--spindle-scenario foodEmpty|foodPopulated|foodOffline|foodError`. The app opens on Food, with Open Food Facts replaced by a stand-in. Add `--spindle-barcodes 5901234123457,5900000000008` to get a button that scans each code in turn; only the first is a known product.

1. Scan the known code. The number pad is open at once. Type `63` and tap **Add 63 g**. The day's total grows by the amount shown, and **Undo** takes it back. The bar with Undo goes away after 10 seconds, except with VoiceOver. Tap **Add** twice quickly: it logs once.
2. Scan the unknown code. Tap **Add product**, fill in the numbers on the pack, save, and log it. Scan it again: it opens straight away. **Edit food** has **Delete food**: the food goes, what was eaten stays, and **Undo** brings it back with its code.
3. Scan a shop's own code (`2001234567893`). Spindle offers search and never looks it up.
4. Search `jajka`, `egg` and `яйця`. Each finds raw egg first. Tap **large** twice: two eggs are 100 g.
5. Tap **Cook a dish**. Add two ingredients, give the cooked weight, save, and log a plate. The plate's energy is its share of the whole pan. A cooked weight over four times what went in is refused.
6. Tap something under **Eaten**. Change the amount, then undo. Delete it, then undo.
7. Go to the previous day and log there. It lands on that day, not today.
8. Tap the total. A nutrient nobody stated says **No data**, and partly known ones say for how many foods.
9. From **More**, import a Fitatu Excel export, then undo the import.
10. In `foodOffline`, scan. Spindle says so and offers **Try again** and **Type it in**. Search still works.
11. In `foodError`, Spindle says the log could not be opened. It never says that nothing was logged.

## What usually lies

- A missing nutrient shown as 0.
- An estimate shown without its margin.
- The Simulator has no camera, so real scanning needs an iPhone.
