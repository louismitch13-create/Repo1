# WizTravel Document & Letter Templates

Reusable **template wording** for the printed documents, extracted from sample PDFs generated during
the final read-only capture. This is the source the vendor system stores per `letter_template`
(the seed captured 25 **titles** but no bodies) plus the fixed layouts of the invoicing documents.

> **PII notice.** The sample PDFs were generated from a **real booking** and therefore contained
> customer personal data. Those raw PDFs are **deliberately NOT committed**. Below, all
> booking/customer-specific values are replaced with `{{placeholders}}`; only the **static template
> text** (legal/boilerplate wording, which contains no PII) is reproduced verbatim. Regenerate raw
> samples from the live system only if needed, and keep them out of version control.

Placeholder key: `{{agency.*}}` = agency/company details (see `agency` table), `{{customer.*}}`,
`{{holiday.*}}` (file_no, departure_date, destination, pax, duration, order_no), `{{user.letter_name}}`
(consultant signing), `{{today}}`, and line collections `{{suppliers[]}}`, `{{accommodation[]}}`,
`{{travellers[]}}`, `{{receipts[]}}`.

---

## 1. Common layout (all documents)

**Header band (from `agency`):**
```
{{agency.name}}
T/a {{agency.trading_name}} {{agency.address1}}, {{agency.town}}, {{agency.county}}
Telephone: {{agency.phone}}
Email: {{agency.email}}     Website: {{agency.website}}
TRN No {{agency.vat_no}}
```

**Recipient block (from `customer`):** name, company_name, address lines, country.

**Meta line:** `Booked By {{user.firstname}}` · `{{document_title}}` · `File No {{holiday.file_no}}` ·
`Order No {{holiday.order_no}}` · `{{today}}` · `Departure Date {{holiday.departure_date}}` ·
`Destination {{holiday.destination}}` · `Pax {{holiday.pax}}` · `Duration {{holiday.duration}}`.

---

## 2. Financial documents (tabular)
**Confirmation/Invoice**, **Credit Note**, **Statement**, **Tax Invoice** share the same body:

- **Supplier cost table:** `Supplier | Bonding No | Booking Reference | Cost` over `{{suppliers[]}}`
  (VAT shown as its own line), ending **Total Travel Cost {{total_cost}}**.
- **Accommodation table:** `Destination | Name | Date | Nts | Room` over `{{accommodation[]}}`.
- **Travellers:** `Name` list (Tax Invoice / Booking Authorisation include passport columns).
- **Other Information:** free text `{{holiday.other_details}}` (e.g. deposit terms, balance-due note).
- **Footer totals:** `Total Cost {{total_cost}}`; **Statement** also adds a **Receipt Amounts** table
  (`Date | Receipt No | Amount | Payment Type` over `{{receipts[]}}`), **Total Paid {{total_paid}}**,
  and **Balance due by return please {{balance}}**.

**Statement / invoice footer — Terms & Conditions (static, verbatim; also editable via `agency.receipt_footer`):**
```
Terms and Conditions:
1. Please ensure that all details on the above confirmation are correct. Any changes/amendments may incur additional charges.
2. Please mention our invoice number when remitting the money to the bank account stated below.
3. Payments must be received in full. All bank payment, currency exchange control or any charges incurred in connection with any payment are the sole responsibility of, and be borne by, the customer.
**Cancellation/Amendment charges apply/Full Terms and Conditions available on request**
```

---

## 3. Receipts
**ATOL / Non-ATOL receipt** — header + amount + payment details, with wording from
`global_settings.receipt_wording_atol` (verbatim):
```
This document is a receipt issued for your financial protection. It is not a confirmation invoice or a ticket. These will be given to you as they are received from the A.T.O.L. Holder. Full details of your booking will be shown on your ticket and your booking is subject to the terms and conditions of the carrying Airline(s). Monies are taken for and on behalf of the A.T.O.L. Holder(s).
```
Invoice ATOL protection wording (`global_settings.invoice_wording_atol`, verbatim):
```
Your Financial Protection:
All monies paid by you for the air holiday package/flights shown are ATOL protected by the Civil Aviation Authority.
Our ATOL number is {{agency.atol_no}}. For more information see our booking terms and conditions.
```

---

## 4. Booking Authorisation (static intro, verbatim)
```
This Booking Form is used where the tour operator does not offer one in their brochure. Acting as your agent we have made the following arrangements for you. Please read in addition to the above information. Please note this is not a holiday confirmation or invoice. This form is issued for your confirmation of the travel arrangements we have made for you. Your official Holiday Confirmation and Invoice will be sent as soon as we receive it from your ATOL Holder/Principal with whom you have a contract. Full and final details of your travel arrangements will be confirmed on your operators official Holiday Confirmation and Invoice.
```
Header note: *"Please check all details, sign and return immediately"*. Includes supplier, accommodation
and traveller tables (with `Title | First | Middle | Surname | DOB | Passport No | Issue Date | Expiry Date`).

## 5. Travel Insurance Disclaimer (static, verbatim)
Header note: *"Please sign and return immediately"*; shows `Tour Operator: {{supplier.name}}`.
```
As a professional travel agent we need to bring to your attention the necessity of taking out comprehensive travel insurance to protect you in respect of the travel arrangements you have booked with us.
The booking conditions of most tour operators require you to obtain adequate holiday insurance. Such insurance should ensure that you are fully covered against unexpected cancellation charges, medical expenses arising abroad, loss of luggage or money and personal liability claims.
It is strongly recommended that you accept either the comprehensive travel insurance offered by us or (if applicable) the insurance arrangements described in the tour operators brochure. You are however free to make your own arrangements provided that (in the case of a tour operators package) the resultant policy is equal or better than the cover being offered. If this is the case then we would ask you to sign the bottom of this letter and return it to us immediately.
I confirm that I have declined to take out the travel insurance cover offered by either the tour operator (if applicable) or the travel agent through whom the above arrangements have been made. I hereby undertake on behalf of myself and all members of my party to arrange travel insurance, which (in the case of a package arrangement) provides comparable cover to that offered in the tour operator's brochure. Furthermore I agree on behalf of myself and all members of my party that should I fail to arrange such insurance, I shall indemnify the tour operator and the travel agent for any costs that arise which would otherwise have been met had such insurance been taken out.
```
Followed by signature/date/name-in-block-capitals lines.

## 6. USA / ESTA Disclaimer (static, verbatim)
Full Visa Waiver Programme text with the ESTA eligibility questions (each answered `Yes / No`):
```
Entry to the United States under the Visa Waiver Programme is subject to a number of strict conditions which include the requirement for you to hold a MACHINE READABLE British Citizen's Passport and if issued after Dec 2005 it needs to have a DIGITAL photo and for you to be able to answer No to the questions below. These questions are reproduced directly from the ESTA website (https://esta.cbp.dhs.gov) which you will be required to complete 72 hours or earlier, prior to travel. This will then be valid for 2 years. All travellers, irrespective of age, must have their own, individual, machine readable passport, which must be valid for six months after the booked return date. ...
Do any of the following apply to you? (Answer Yes or No)
- Do you have a physical or mental disorder; or are you a drug abuser or addict; or do you currently have any of the following diseases: Chancroid, Gonorrhea, Granuloma Inguinale, Leprosy infectious, Lymphogranuloma venereum, Syphilis infectious, Active Tuberculosis?
- Have you ever been arrested or convicted for a crime that resulted in serious damage to property, or serious harm to another person or government authority?
- Have you ever violated any law related to possessing, using, or distributing illegal drugs?
- Do you seek to engage in or have you ever engaged in terrorist activities, espionage, sabotage, or genocide?
- Have you ever committed fraud or misrepresented yourself or others to obtain, or assist others to obtain, a visa or entry into the United States?
- Are you currently seeking employment in the United States or were you previously employed in the United States without prior permission from the U.S. government?
- Have you ever been denied a U.S. visa ... or been refused admission ... at a U.S. port of entry?
```

## 7. Letter documents (customer/supplier correspondence)
Signed `{{user.letter_name}}` / `{{agency.name}}`, dated `{{today}}`.

**Cancellation** (to supplier/operator):
```
Dear Sir / Madam
Re: {{customer.name}} / {{holiday.departure_date}} / {{note}}
We regret to advise you that the above passengers have today instructed us to cancel the bookings made. Would you please make the necessary arrangements and let us have a cancellation invoice and a cheque for any refund due as soon as possible but in any event no later than fourteen days from the date of this letter.
Yours faithfully
```

**Balance Reminder** (to customer):
```
Dear {{customer.firstname}}
File No {{holiday.file_no}} — Your {{holiday.destination}} travel arrangements
With reference to your forthcoming travel arrangements, may we remind you that the last date for payment of the balance outstanding is as above.
Please contact us if there are any problems with regard to the amount outstanding as late payment can cause delay in the dispatch of tickets or, in some cases, cancellation of the holiday.
If payment has already been sent, we apologise for troubling you, but would ask that you contact us in case the payment has gone astray.
May we take this opportunity of thanking you for booking with us and if we can help in any further way please do get in touch.
Yours sincerely
```

**Final Demand** (to customer):
```
Dear {{customer.firstname}}
File No {{holiday.file_no}} — Your {{holiday.destination}} travel arrangements
With reference to your forthcoming travel arrangements, we are obliged to inform you that the payment for this is still outstanding.
Please contact us urgently to let us know when we can expect payment or to advise us if there are any problems with regard to the amount outstanding as late payment can cause delay in the despatch of tickets or, in some cases, cancellation of the holiday. If payment is not received by the cancellation date, prior to further cancellation charges starting, then, in accordance with the tour operators booking conditions, we shall be obliged to cancel the holiday which will mean the loss of any amounts previously paid.
If payment has already been sent, we apologise for troubling you, but would ask that you contact us in case the payment has gone astray.
Yours sincerely
```

**Welcome Home** (to customer):
```
Dear {{customer.firstname}}
File No {{holiday.file_no}} — Your {{holiday.destination}} travel arrangements
Welcome Home! All of us would like to thank you for your booking and hope that the arrangements made on your behalf were both successful and enjoyable.
We are very interested in any comments you might have regarding the arrangements, good or bad, to help us improve the service and products offered.
We look forward to seeing you again and hope that we may be of assistance to you with your future travel plans.
Yours sincerely
```

**Other document types** captured (layout only; wording is short/standard — regenerate a sample if
exact text is needed): File Front, Hotel Voucher, TOD, Itinerary, Confirmation (Overseas/UK Paid),
Tickets Ready, Tickets Posted, Operator Changed, Customer Complaint, Letterhead (blank), and the
self-billing commission invoice (`holidaycomm.php` → Print).

---

## 8. Mapping to the rebuild
- Seed `letter_template.body` (and receipt/invoice wording) from the verbatim blocks above.
- Documents are agency-branded: header/footer pull from `agency` (+ `agency.receipt_footer`,
  `global_settings.*_wording_*`, `agency.atol_no`).
- The financial documents are computed views over `holiday` + `holiday_supplier` +
  `holiday_accommodation` + `holiday_traveller` + `money_in`; totals = Σcost / Σreceipts / balance.
- Render via the documents engine (spec §; architecture §4) and write a `print_log` row per render.
