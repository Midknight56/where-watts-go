# Sources read by the lane on 22 Nov 2026 (copy the quotes word for word; do not change them)

## Method (shared/rules/method.json)

Page: U.S. Department of Energy, Energy Saver, "Estimating Appliance and Home Electronic Energy Use",
https://www.energy.gov/energysaver/estimating-appliance-and-home-electronic-energy-use
On 22 Nov 2026 the live page answered HTTP 404 to a script. Read from the Internet Archive copy of 1 Jul 2026:
http://web.archive.org/web/20260701182252/https://www.energy.gov/energysaver/estimating-appliance-and-home-electronic-energy-use

Quotes:
- "(Wattage × Hours Used Per Day) ÷ 1000 = Daily Kilowatt-hour (kWh) consumption"
- "Daily kWh consumption × number of days used per year = annual energy consumption"
- "If the wattage is not listed on the appliance, you can still estimate it by finding the electrical current draw (in amperes) and multiplying that by the voltage used by the appliance."
- "The wattage listed is the maximum power drawn by the appliance."
- "To estimate the number of hours that a refrigerator actually operates at its maximum wattage, divide the total time the refrigerator is plugged in by three."

## Duty table (shared/rules/duty.json)

Only the refrigerator row has a source: 33 percent, from the last quote above. Every other row (freezer, A/C,
water heater) has default 100, source null and the note "runs part of the time?" until a lane reads a source.

## Typical values (shared/rules/typical.json), read 22 Nov 2026

1. U.S. Department of Energy, EERE, "Energy Efficiency in the Home" (NREL lesson), Data Sheets 1a to 1c,
   "Standard Appliance Energy Consumption": https://www1.eere.energy.gov/education/pdfs/efficiency_energyinhome.pdf
   (HTTP 200). Columns: Appliance, Average Wattage, Monthly Hours of Use. PDF made 2007, changed 2010: old models.
   34 rows copied; each row's quote is the table row as printed (line breaks joined), checked word for word.
2. Display Energy Use in Homes, Fraunhofer USA, DOE SSL Workshop, 2 Feb 2022 (hosted on energy.gov):
   https://www.energy.gov/sites/default/files/2022-02/ssl-rd22_urban_display.pdf (HTTP 200). Quotes:
   "81 W active mode" and "5.8 hours/day per TV". Not a DOE author: a third party talk on a DOE site.

Tried and not used: Silicon Valley Power appliance chart (HTTP 403 to a script), Duke Energy chart PDF (HTTP 403),
Natural Resources Canada "Choosing and Using Appliances With EnerGuide" (HTTP 200, no watts table).
No row gives a duty share, so duty.json still applies.
