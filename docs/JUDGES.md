# Testing Where Watts Go

Where Watts Go shows where your power bill goes and what you could save.

## Open it

- Web. Open `https://where-watts-go.web.app` in Chrome on a computer or phone.
- Android. The app file (an APK) is uploaded with the entry. It needs Android 8 or newer. See **Install on Android** below.
- iPhone. There is no TestFlight link. Build the app from this repo on a Mac with Xcode, as **iPhone** in `README.md`
  says. It needs iOS 26 or newer. Model answers need your own Firebase config file in the build.

## Logins

You can take the tour, type your data, and see the split without signing in or paying.

## Install on Android

1. Download the app file from the entry on the phone. Open it from the download notice or from **Files**, then **Downloads**.
2. If Android asks, press **Settings** and turn on **Allow from this source**. Go back and open the file again.
3. Press **Install**, then **Open**.
4. The first card reads “See where your power goes”.

## Test steps (web)

1. Take the tour. Press **Next** twice. The third card says “You choose what syncs”.
2. Set up Home. Press **Start** to open **Name your workspace**. Enter `Home` in **Workspace name**. Choose **USD** under **Money**. Press **Start**.
3. With **Cloud help** still off, press **Add a thing**, then **Type the label**. Enter `Lamp rated 7.5 W` in **Type the label** and press **Read label**. **Watts** fills in with 7.5, the **On this device** chip appears, and nothing asks to send. This read needs Chrome’s own model, which **More** then **On device model** shows how to get and tells you when it is ready. Without the model, the app says “Type the label or pick a typical value.” Fill in **Watts** by hand if **Read label** is missing. Press **Back** to leave the lamp unsaved.
4. Turn on **Cloud help** so the app can answer even when this device has no model. Press **More**, turn on **Cloud help**, then press **Continue**. Answer **Are you 18 or older?** with **Yes**. Pick your country under **Where do you live?** and press **Continue**. Check that **Cloud help** is on. On a computer where Chrome’s own model is ready, the app still tries to read the label and hours on the device first.
5. Press **Home**, then **Add a thing** and **Type the label**. Enter `A/C rated input 1,350 W` in **Type the label** and press **Read label**. If **What goes up** opens, check the words and press **Send**. **Watts** fills in with 1350. The answer shows **In the cloud** or **On this device**. Enter `A/C` in **Thing**, `8` in **Hours a day** and `50` in **Runs part of the time?**. Press **Save**, then **Back**. Repeat **Add a thing** and **Type the label** for the four rows below. Fill in the fields by hand, then press **Save** and **Back** after each row. Check that all five names appear on **Home**.

   | **Thing** | **Watts** | **Hours a day** | **Runs part of the time?** |
   | --- | --- | --- | --- |
   | Fridge | 100 | 24 | 100 |
   | Fan | 100 | 8 | 100 |
   | TV | 200 | 2 | 100 |
   | Light | 100 | 12 | 100 |

6. Press **Hours**. Enter `TV about 4 hours` in **Hours** and press **Read hours**. If **What goes up** opens, press **Send**. Press **Confirm** on the **TV** suggestion for **4 h**. The **TV** changes from **2** to **4** hours and the **A/C** stays at **8**. Press **Save**.
7. Press **Add a bill**, then **Type the bill**. Enter `2026-10-01` in **Bill start date** and `2026-10-31` in **Bill end date**. Enter `400` in **Energy used** and `150.00` in **Total amount**. Choose **Estimated** under **How the bill got the reading**. Press **Save**, then **See the split**. Read “The A/C is $61 of your $150.” and “Your list explains 318 of 400 kWh.” The rest appears under **Unexplained**. A kWh is a unit of energy.
8. Press **Back**, then **Cut list** and **Write**. If **What goes up** opens, press **Send**. The app writes each cut from your numbers. The model says where to start. Press the first **Mark done**. It changes to **Mark as not done**.
9. Press **Back**, then **Meter** and **Type a reading**. Enter `2026-10-31` in **Date** and `1000` in **Reading**. Press **Save** and check that the reading is listed. Press **Bill check**. It says “The bill says it was estimated.” Press **Open note**. Enter `Alex Lee` in **Your name** and `12345` in **Account number**. Read the note about the Oct 31, 2026 bill. **Copy** is ready.
10. Press **Back** twice to return to **Bills**, then press **Rates**. In **Paste the schedule**, enter these two public rate lines.

   ```text
   Energy costs $0.25 per kWh.
   The fixed charge is $9.
   ```

   Press **Read schedule**, then **Send** in **What goes up**. Each card quotes the schedule’s own words.
11. Press **More**, then **Ledger**. Check the counts under **On this device** and **In the cloud**. Press **Back**, then **Delete my data** to see what it would remove.

## What each AI path shows

| Path | When | What you see |
| --- | --- | --- |
| On the device | The device has a model ready | Step 3 reads a label with **Cloud help** off. Label and hours reads try the device first. The answer shows **On this device**. |
| In the cloud | **Cloud help** is on and the request can go to the cloud | Before a send, **What goes up** shows the words that will leave. Press **Send** to approve. An answer from the cloud shows **In the cloud**. Rate schedules use the cloud. |
| No model and no signal | The app cannot read the label | Use **Type the label** and fill in the values yourself. You can save them and check the split offline. |
| Cloud waiting | A public rate schedule is queued while offline | The app says “Waiting for a connection.” |
| Ledger | Any time | **More**, then **Ledger** shows how many answers came from each side, are waiting, or were rejected by checks. |

Get Chrome’s model on a computer. Open **More**, then **On device model**.

1. If you see **How to turn it on**, open it for help. Update Chrome at `chrome://settings/help`.
2. Come back and press **Get the model** when it appears. Wait for “Ready. Works with no signal.”

Chrome needs 22 GB of free space where it stores your profile. It also needs more than 4 GB of video memory, or at least 16 GB of memory and 4 processor cores. Use a connection without a data limit for the one time download. Chrome on Android and iPhone does not offer this model.

Source: https://developer.chrome.com/docs/ai/prompt-api (last updated October 21, 2026; read 22 Nov 2026).

## More

- **Cloud help** is optional. **What goes up** shows what the app would send.
- **Delete my data** first shows **Delete your data**. Press **Next** to see **Type: Delete my data** and **Delete**. Stop at the first screen if you want to keep the data.

## Android and iPhone

- Android. Follow the web steps on the phone. On Android, **Save** on a new thing goes straight back to **Home**, so skip the **Back** after it in step 5. In step 6, press **TV 4 h**, then **Save**. Open **More**, then **On device model** to check the phone’s model. Press **Get the model** if offered. If the phone has no model, it says “This device has no on device model.”
- iPhone. Build it from this repo (**iPhone** in `README.md`). Open **More**, then **On device model** to check whether
  the phone can use its own model. On iPhone, label and meter photos (**Photo**) are read in the cloud, so they need a
  connection and **Cloud help**. A typed label is read on the phone, also with no signal.
