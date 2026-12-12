# CarPlay entitlement request

Draft of the request for Apple's CarPlay entitlement, to be submitted by the
account holder of the Apple Developer Program team at
<https://developer.apple.com/contact/carplay/> (signed in). Apple's form asks for
the app, the category and how CarPlay is used; the exact fields may differ from
the ones below. Values in `<…>` are to be filled in by the operator.

Status: submitted 2026-12-03, approved 2026-12-04. Apple assigned the CarPlay
Driving Task App entitlement to team `7Q9KG56GU6`. For the Driving Task category
the form sent only the category and the team on accepting the CarPlay
Entitlement Addendum; the request text below was not sent and is kept for any
follow-up from Apple.

## Before submitting

- A paid Apple Developer Program membership (the form is only available to it).
- A bundle id registered for the app: proposed `com.zajdasoft.dato.receipt`.

## Category

**Driving Task.** Apple describes it as apps that help people with tasks related
to driving. Our CarPlay scope is deliberately narrow and driving-related: the
trip logbook and the expenses of the trip. Receipt verification itself is never
offered in CarPlay; it happens on the phone while parked.

## Request text

**App name:** Dato Receipt

**Developer / company:** Zajdasoft s.r.o., Czech Republic

**Bundle id:** `com.zajdasoft.dato.receipt`

**App Store status:** in development; TestFlight builds planned.

**Description of the app:**

Dato Receipt captures business expenses at the moment they happen. Drivers scan
receipts for fuel, parking, tolls and materials with the phone or with a
scanner mounted in the vehicle; the app extracts the data, the user verifies it
on the phone, and the app produces structured accounting documents (ISDOC, the
Czech e-invoice standard) for the accountant. It is aimed at small businesses
and company fleets, where receipts from trips are routinely lost.

**How the app uses CarPlay:**

The CarPlay scene supports tasks that belong to the trip itself, with glanceable
templates and no text entry:

1. **Trip logbook.** Start and end a trip and mark it business or private with
   one tap (`CPGridTemplate`). The Czech vehicle logbook (`kniha jízd`) is a
   legal requirement for business use of a car; today drivers fill it in from
   memory afterwards.
2. **Trip expenses.** A short list of receipts captured during the current trip,
   each with merchant and amount, and the number waiting for verification
   (`CPListTemplate`, read-only). It tells the driver that the receipt from the
   fuel station or the car park was captured, so it is not lost.
3. **Reminder at the end of a trip.** When the trip ends, an alert
   (`CPAlertTemplate`) says how many receipts wait for verification on the phone.

Nothing in CarPlay asks the driver to read a receipt, compare data or type.
Verification happens on the phone, while parked.

**Why it belongs in CarPlay:** the trip and its costs happen in the car. Logging
the trip and knowing that the receipt was captured, without picking up the
phone, removes a reason to handle the phone while driving.

## After approval

Apple adds the entitlement to the team; regenerate the development provisioning
profile with it, add the CarPlay key to `apps/ios` entitlements, and the app can
be run in CarPlay on a real iPhone and car. Distribution approval may be a
separate step.
