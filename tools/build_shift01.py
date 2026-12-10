#!/usr/bin/env python3
"""Builds data/shifts/shift01.json: the night shift of 10 December 2026.

One consistent dataset (company, staff, devices, sign-ins, email, URL clicks, mailbox
audit logs, travel requests) with two incidents layered on top:

  ALR-10442  Late-night sign-in from abroad     Benign Positive  (open at shift start)
  ALR-10447  Inbox rule after an unfamiliar sign-in  True Positive  (arrives at 03:08)

Seeded, so the output is identical on every run; CI checks the committed file matches.
All people, companies and domains are fictional (.example). IP addresses come from the
RFC 5737 documentation ranges. MITRE ATT&CK IDs are from memory: verify before release.
"""
import json
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

SEED = 1001
DOMAIN = "haldenrowe.example"
OUT = Path(__file__).resolve().parent.parent / "data" / "shifts" / "shift01.json"
OFFICE_IP = "203.0.113.10"
APPS = ["Outlook", "Teams", "SharePoint", "Warehouse Portal"]
D8 = datetime(2026, 12, 8, tzinfo=timezone.utc)
D9 = D8 + timedelta(days=1)
D10 = D8 + timedelta(days=2)

# (short name, display name, role, works nights)
STAFF = [
    ("lena.marsh", "Lena Marsh", "Key Account Manager", False),
    ("tom.bryce", "Tom Bryce", "Fleet Coordinator", False),
    ("aisha.karim", "Aisha Karim", "Finance Analyst", False),
    ("owen.pryce", "Owen Pryce", "IT Administrator", False),
    ("mei.tanaka", "Mei Tanaka", "Procurement Lead", False),
    ("sam.okoro", "Sam Okoro", "HR Partner", False),
    ("ravi.menon", "Ravi Menon", "Operations Manager", False),
    ("clara.voss", "Clara Voss", "Customer Service", False),
    ("jon.hale", "Jon Hale", "Sales Executive", False),
    ("nadia.ferreira", "Nadia Ferreira", "Planner", False),
    ("dev.chauhan", "Dev Chauhan", "Night Warehouse Supervisor", True),
    ("ellie.ward", "Ellie Ward", "Night Dispatch Clerk", True),
]
DAY_STAFF = [s for s, _n, _r, night in STAFF if not night]

PHISH_SENDER = "billing@northgate-freight-invoices.example"
PHISH_URL = "https://northgate-freight-invoices.example/view/88213"
PHISH_SUBJECT = "Overdue invoice INV-88213 - payment required"
REAL_SUPPLIER = "accounts@northgatefreight.example"
ATTACKER_IP = "198.51.100.150"
LISBON_IP = "192.0.2.44"


def upn(short):
    return f"{short}@{DOMAIN}"


def iso(dt):
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


class World:
    """Collects table rows. A row may carry a '_tag' so stories can find its id later."""

    def __init__(self, rng):
        self.rng = rng
        self.tables = {}
        self.home_ip = {s: f"198.51.100.{20 + i}" for i, (s, *_r) in enumerate(STAFF)}
        self.device_of = {}

    def add(self, table, row, tag=None):
        if tag:
            row["_tag"] = tag
        self.tables.setdefault(table, []).append(row)
        return row

    def signin(self, dt, short, app, ip, city, country, result=0, mfa=None, device=None, tag=None):
        dev_name, dev_id = device if device is not None else self.device_of[short]
        if mfa is None:
            mfa = "Not required (trusted office network)" if ip == OFFICE_IP else "MFA completed (Authenticator app)"
        return self.add("SigninLogs", {
            "TimeGenerated": iso(dt), "UserPrincipalName": upn(short), "AppDisplayName": app,
            "IPAddress": ip, "City": city, "Country": country, "DeviceName": dev_name, "DeviceId": dev_id,
            "ResultType": result,
            "ResultDescription": "Success" if result == 0 else "Invalid username or password",
            "MfaDetail": mfa if result == 0 else "Not reached",
        }, tag)

    def email(self, dt, sender, recipient, subject, action="Delivered", urls=0, tag=None):
        return self.add("EmailEvents", {
            "TimeGenerated": iso(dt), "SenderAddress": sender, "RecipientAddress": recipient,
            "Subject": subject, "DeliveryAction": action, "UrlCount": urls,
        }, tag)

    def click(self, dt, short, url, action, tag=None):
        return self.add("UrlClickEvents", {
            "TimeGenerated": iso(dt), "AccountUpn": upn(short), "Url": url, "ActionType": action,
        }, tag)

    def audit(self, dt, short, operation, ip, details, tag=None):
        return self.add("MailboxAuditLogs", {
            "TimeGenerated": iso(dt), "UserId": upn(short), "Operation": operation,
            "ClientIP": ip, "Details": details,
        }, tag)

    def finish(self):
        """Sorts rows by time, assigns ids and returns (tables, tag -> [ids])."""
        prefixes = {"SigninLogs": "si", "Devices": "dv", "TravelRequests": "tr",
                    "EmailEvents": "em", "UrlClickEvents": "uc", "MailboxAuditLogs": "au"}
        tags = {}
        for name, rows in self.tables.items():
            if rows and "TimeGenerated" in rows[0]:
                rows.sort(key=lambda r: r["TimeGenerated"])
            for i, row in enumerate(rows):
                row["_id"] = f"{prefixes[name]}-{i + 1:03d}"
                tag = row.pop("_tag", None)
                if tag:
                    tags.setdefault(tag, []).append(row["_id"])
        return self.tables, tags


def build_world(rng):
    w = World(rng)
    # Devices.
    for idx, (short, *_r) in enumerate(STAFF):
        initials = "".join(p[0] for p in short.split(".")).upper()
        name = f"LAPTOP-{initials}{idx + 1:02d}"
        dev_id = f"dvc-{rng.getrandbits(32):08x}"
        w.device_of[short] = (name, dev_id)
        w.add("Devices", {"DeviceId": dev_id, "DeviceName": name, "Owner": upn(short),
                          "OS": rng.choice(["Windows 11 23H2", "Windows 11 24H2"]),
                          "Compliant": short != "jon.hale",  # Jon missed an update; unrelated.
                          "EnrolledOn": f"2025-{rng.randint(1, 12):02d}-{rng.randint(1, 28):02d}"},
              tag="jon_device" if short == "jon.hale" else ("lena_device" if short == "lena.marsh" else None))
    w.add("Devices", {"DeviceId": f"dvc-{rng.getrandbits(32):08x}", "DeviceName": "KIOSK-WH01",
                      "Owner": upn("dev.chauhan"), "OS": "Windows 11 IoT", "Compliant": True,
                      "EnrolledOn": "2024-03-02"})

    # Daytime sign-ins on 8 and 9 December.
    for day in range(2):
        base = D8 + timedelta(days=day)
        for short in DAY_STAFF:
            latest = 12.0 if (short == "lena.marsh" and day == 1) else 18.5  # Lena leaves for her flight.
            for _ in range(rng.randint(3, 6)):
                t = base + timedelta(hours=rng.uniform(7.5, latest))
                ip = OFFICE_IP if rng.random() < 0.7 else w.home_ip[short]
                tag = "lena_gb" if short == "lena.marsh" else None
                w.signin(t, short, rng.choice(APPS), ip, "Manchester", "GB", tag=tag)
    # Night staff sign in late; that is normal for them.
    for start in [D8 + timedelta(hours=21), D9 + timedelta(hours=21)]:
        for short in ["dev.chauhan", "ellie.ward"]:
            for _ in range(rng.randint(3, 5)):
                t = start + timedelta(hours=rng.uniform(0, 6.4))
                if t < D10 + timedelta(hours=3, minutes=20):
                    w.signin(t, short, rng.choice(["Warehouse Portal", "Teams", "Outlook"]), OFFICE_IP, "Manchester", "GB")
    # Known noise: Tom's old phone retrying an expired password through a VPN exit.
    t = D9 + timedelta(hours=22, minutes=3)
    while t < D10 + timedelta(hours=3, minutes=20):
        w.signin(t, "tom.bryce", "Exchange ActiveSync", "198.51.100.200", "Amsterdam", "NL",
                 result=50126, device=("(unregistered)", ""), tag="tom_noise")
        t += timedelta(minutes=30, seconds=rng.randint(-40, 40))

    # Ordinary email traffic.
    externals = ["news@logistics-weekly.example", "noreply@payroll-portal.example",
                 "orders@harbourline.example", REAL_SUPPLIER, "events@freight-forum.example"]
    subjects = ["Weekly route plan", "Re: delivery slot change", "Payroll reminder", "Customer escalation",
                "Minutes: ops stand-up", "Re: pallet count", "Quarter-end checklist", "Fleet maintenance window",
                "Re: customs paperwork", "Lunch & learn: Excel tips"]
    for day in range(2):
        base = D8 + timedelta(days=day)
        for _ in range(22):
            t = base + timedelta(hours=rng.uniform(7.0, 18.0))
            if rng.random() < 0.6:
                sender = upn(rng.choice(DAY_STAFF))
            else:
                sender = rng.choice(externals[:3] + externals[4:])
            w.email(t, sender, upn(rng.choice(DAY_STAFF)), rng.choice(subjects), urls=rng.choice([0, 0, 1, 2]))
    for _ in range(10):
        t = D8 + timedelta(hours=rng.uniform(8, 42))
        w.click(t, rng.choice(DAY_STAFF), rng.choice([
            "https://intranet.haldenrowe.example/routes", "https://www.logistics-weekly.example/issue/412",
            "https://payroll-portal.example/payslips", "https://harbourline.example/track"]), "ClickAllowed")

    # Ordinary mailbox changes (one of them is a harmless inbox rule).
    w.audit(D8 + timedelta(hours=11, minutes=20), "clara.voss", "New-InboxRule", OFFICE_IP,
            "Name: 'Newsletters'; FromAddressContainsWords: news@; MoveToFolder: Newsletters", tag="clara_rule")
    w.audit(D8 + timedelta(hours=14, minutes=5), "owen.pryce", "Add-MailboxPermission", OFFICE_IP,
            "Grant FullAccess on shared mailbox dispatch@ to ellie.ward (ticket INC-5490)")
    w.audit(D9 + timedelta(hours=15, minutes=58), "lena.marsh", "Set-MailboxAutoReplyConfiguration",
            w.home_ip["lena.marsh"],
            "AutoReplyState: Enabled; Message: 'I'm at the Lisbon Logistics Expo until 12 Dec. Jon Hale is covering.'",
            tag="lena_autoreply")

    # Travel requests.
    for req, who, dest, dep, ret, status, by in [
            ("TR-2291", "ravi.menon", "Rotterdam, NL", "2026-11-17", "2026-11-19", "Completed", "mei.tanaka"),
            ("TR-2304", "lena.marsh", "Lisbon, PT", "2026-12-09", "2026-12-12", "Approved", "ravi.menon"),
            ("TR-2307", "jon.hale", "Dublin, IE", "2026-12-15", "2026-12-16", "Pending", ""),
            ("TR-2310", "nadia.ferreira", "Porto, PT", "2027-01-11", "2027-01-14", "Approved", "ravi.menon")]:
        w.add("TravelRequests", {"RequestId": req,
                                 "Employee": upn(who), "Destination": dest, "DepartDate": dep, "ReturnDate": ret,
                                 "Status": status, "ApprovedBy": upn(by) if by else ""},
              tag="lena_travel" if who == "lena.marsh" else None)
    return w


def story_lena(w):
    """Case 1: Lena signs in from Lisbon on her own laptop after one typo. Benign."""
    dev = w.device_of["lena.marsh"]
    w.signin(D9 + timedelta(hours=13, minutes=48), "lena.marsh", "Outlook", w.home_ip["lena.marsh"], "Manchester", "GB", device=dev, tag="lena_gb")
    w.signin(D9 + timedelta(hours=16, minutes=2), "lena.marsh", "Teams", w.home_ip["lena.marsh"], "Manchester", "GB", device=dev, tag="lena_gb")
    w.signin(D10 + timedelta(hours=2, minutes=12, seconds=5), "lena.marsh", "Outlook", LISBON_IP, "Lisbon", "PT", result=50126, device=dev, tag="lena_typo")
    w.signin(D10 + timedelta(hours=2, minutes=14, seconds=37), "lena.marsh", "Outlook", LISBON_IP, "Lisbon", "PT", device=dev, tag="lena_alert")
    w.signin(D10 + timedelta(hours=2, minutes=19, seconds=50), "lena.marsh", "Warehouse Portal", LISBON_IP, "Lisbon", "PT", device=dev, tag="lena_portal")


def story_aisha(w):
    """Case 2: credential phishing through an attacker-in-the-middle page, then token
    replay at night, an inbox rule to hide replies, and a fraudulent payment request."""
    no_device = ("(unregistered)", "")
    # The genuine supplier's invoice the same morning (decoy).
    w.email(D9 + timedelta(hours=10, minutes=12), REAL_SUPPLIER, upn("aisha.karim"),
            "Invoice INV-88190 for November", urls=1, tag="real_invoice")
    # The phishing email to three people.
    for short in ["aisha.karim", "mei.tanaka", "sam.okoro"]:
        w.email(D9 + timedelta(hours=17, minutes=31, seconds=8), PHISH_SENDER, upn(short), PHISH_SUBJECT,
                urls=1, tag="phish_aisha" if short == "aisha.karim" else "phish_others")
    w.click(D9 + timedelta(hours=17, minutes=46, seconds=51), "aisha.karim", PHISH_URL, "ClickAllowed", tag="aisha_click")
    w.click(D9 + timedelta(hours=18, minutes=2, seconds=10), "sam.okoro", PHISH_URL, "ClickBlocked", tag="sam_blocked")
    # The fake page relays her login, so the attacker's server signs in and she approves MFA.
    w.signin(D9 + timedelta(hours=17, minutes=47, seconds=30), "aisha.karim", "Outlook", ATTACKER_IP, "Frankfurt", "DE",
             device=no_device, tag="aitm_signin")
    # Overnight the attacker reuses the stolen session token: no password, no MFA prompt.
    for minutes, app in [(51, "Outlook"), (63, "Exchange Online")]:
        w.signin(D10 + timedelta(hours=2, minutes=minutes, seconds=19), "aisha.karim", app, ATTACKER_IP, "Frankfurt", "DE",
                 mfa="MFA requirement satisfied by claim in the token", device=no_device, tag="token_replay")
    w.audit(D10 + timedelta(hours=2, minutes=58, seconds=40), "aisha.karim", "New-InboxRule", ATTACKER_IP,
            "Name: '..'; SubjectOrBodyContainsWords: invoice, payment, bank; MoveToFolder: RSS Feeds; MarkAsRead: True",
            tag="evil_rule")
    w.email(D10 + timedelta(hours=3, minutes=4, seconds=12), upn("aisha.karim"), upn("mei.tanaka"),
            "Re: Northgate Freight - updated bank details", tag="bec_email")


def incident_lena(ids):
    lena = upn("lena.marsh")
    return {
        "id": "ALR-10442",
        "arrives_at": "2026-12-10T02:14:37Z",
        "title": "Late-night sign-in from abroad",
        "alert": {
            "id": "ALR-10442", "rule": "Sign-in from a country not seen for this user in 30 days",
            "severity": "Medium", "time": "2026-12-10T02:14:37Z", "user": lena, "host": "LAPTOP-LM01",
            "summary": "Successful sign-in to Outlook from Lisbon, Portugal (PT). This user's sign-ins in the "
                       "last 30 days were all from Great Britain (GB).",
            "entities": [
                {"type": "Account", "value": lena, "query": f'SigninLogs | where UserPrincipalName == "{lena}" | order by TimeGenerated desc'},
                {"type": "Host", "value": "LAPTOP-LM01", "query": 'Devices | where DeviceName == "LAPTOP-LM01"'},
                {"type": "IP", "value": LISBON_IP, "query": f'SigninLogs | where IPAddress == "{LISBON_IP}"'},
            ],
        },
        "comments": [{"author": "Priya Shah (evening shift)", "time": "2026-12-10T02:28:00Z",
                      "text": "Came in just after 02:00 and I didn't get to it before handover. My handover notes are in your mail."}],
        "sla": {"name": "Medium severity", "acknowledge_minutes": 30, "resolve_minutes": 120},
        "playbook": {"name": "Suspicious sign-in triage", "steps": [
            {"id": "pb1", "text": "Find the raw sign-in event behind the alert."},
            {"id": "pb2", "text": "Compare it with the user's normal sign-in pattern."},
            {"id": "pb3", "text": "Check whether the device is known and trusted."},
            {"id": "pb4", "text": "Look for a legitimate reason for the activity."},
            {"id": "pb5", "text": "Look for signs of password guessing or attacker follow-up."},
            {"id": "pb6", "text": "Decide on a proportionate response."}]},
        "truth": {
            "classification": "BenignPositive",
            "summary": "Lena Marsh flew to Lisbon on 9 December for a trip her manager approved (TR-2304). At 02:12 she "
                       "mistyped her password once, then signed in at 02:14 from her own company laptop and completed "
                       "MFA. The rule fired correctly, because Portugal really was a new country for her, but the "
                       "activity was legitimate. Correct outcome: Benign Positive, no containment.",
            "timeline": [
                {"time": "2026-12-09T16:02:00Z", "text": "Last sign-in from Manchester, on her own laptop."},
                {"time": "2026-12-09 (evening)", "text": "Flies to Lisbon; travel approved in TR-2304."},
                {"time": "2026-12-10T02:12:05Z", "text": "One failed sign-in from Lisbon: wrong password."},
                {"time": "2026-12-10T02:14:37Z", "text": "Successful sign-in with MFA from the same laptop. Alert fires."},
                {"time": "2026-12-10T02:19:50Z", "text": "Opens the Warehouse Portal from the same laptop."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_alert", "task": "Find the sign-in that triggered the alert",
             "finding": "The alerting sign-in: Outlook from Lisbon on LAPTOP-LM01, MFA completed",
             "row_ids": ids["lena_alert"], "why": "Always start from the raw event behind the alert, not the alert's summary.",
             "how": f'SigninLogs | where UserPrincipalName == "{lena}" and Country == "PT"'},
            {"id": "cp_history", "task": "Review the user's sign-in history before the alert",
             "finding": "Her earlier sign-ins were from Manchester on the same laptop", "row_ids": ids["lena_gb"],
             "why": "Last UK sign-in at 16:02, roughly ten hours before the alert: enough time for a flight, so there is no impossible travel.",
             "how": f'SigninLogs | where UserPrincipalName == "{lena}" | order by TimeGenerated desc'},
            {"id": "cp_failed", "task": "Explain the failed sign-in just before the alert",
             "finding": "The failed attempt at 02:12 was a single wrong password", "row_ids": ids["lena_typo"],
             "why": "One failure followed by a success on the same device looks like a typo, not password guessing, which shows many failures.",
             "how": f'SigninLogs | where UserPrincipalName == "{lena}" and ResultType != 0'},
            {"id": "cp_device", "task": "Verify the device used for the sign-in",
             "finding": "The Lisbon sign-in came from Lena's own registered, compliant laptop", "row_ids": ids["lena_device"],
             "why": "Same DeviceId as her enrolled laptop in the Devices table. A stolen password alone does not give an attacker her managed device.",
             "how": 'Devices | where DeviceName == "LAPTOP-LM01"'},
            {"id": "cp_reason", "task": "Look for a business reason for the location",
             "finding": "Lena has approved travel to Lisbon for these dates",
             "row_ids": ids["lena_travel"] + ["m-01"] + ids["lena_autoreply"],
             "why": "TR-2304 places her in Lisbon from 9 to 12 December, approved by her manager; an all-staff email and her own out-of-office say the same.",
             "how": 'TravelRequests | where Employee contains "lena"',
             "how_alt": "Or: the all-staff email from Ravi Menon in Mail, or her out-of-office setting in the mailbox audit log."},
        ],
        "decoys": [
            {"label": "Tom Bryce's failed sign-ins from Amsterdam", "row_ids": ids["tom_noise"],
             "why": "Known noise from the handover (INC-5521), unrelated to Lena's alert."},
            {"label": "Jon Hale's non-compliant laptop", "row_ids": ids["jon_device"],
             "why": "A real hygiene issue, but nothing to do with this alert."},
            {"label": "The IT ticket about Tom's phone (INC-5521)", "row_ids": ["m-05"],
             "why": "Explains known noise for a different user; not evidence about Lena."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "reset_password": "Forces a travelling colleague to reset her password mid-trip for legitimate activity.",
                "revoke_sessions": "Signs Lena out of everything abroad for legitimate activity.",
                "disable_account": "Locks a Key Account Manager out during a customer expo, for approved travel.",
                "isolate_host": "Cuts her laptop off the network although nothing on it is suspicious.",
                "escalate": "Pages the shift lead at 3 am for approved business travel.",
            },
        },
        "feedback": {
            "TruePositive": "Nothing here points to compromise: own managed laptop, approved travel, MFA completed, and a believable gap since the last UK sign-in.",
            "BenignPositive": "The activity really happened and the rule matched it, but it was legitimate business travel.",
            "FalsePositive": "False Positive is for when the rule fires on activity that did not happen or does not match the rule. Here the sign-in really came from a new country, so the rule worked; the activity was simply legitimate: Benign Positive.",
        },
    }


def incident_aisha(ids):
    aisha = upn("aisha.karim")
    return {
        "id": "ALR-10447",
        "arrives_at": "2026-12-10T03:08:12Z",
        "title": "Inbox rule after an unfamiliar sign-in",
        "alert": {
            "id": "ALR-10447", "rule": "Suspicious inbox rule created after a sign-in from an unfamiliar IP",
            "severity": "High", "time": "2026-12-10T03:08:12Z", "user": aisha, "host": "-",
            "summary": f"A new inbox rule was created for {aisha} minutes after a sign-in from {ATTACKER_IP} "
                       "(Frankfurt, DE). The rule moves messages and marks them as read.",
            "entities": [
                {"type": "Account", "value": aisha, "query": f'SigninLogs | where UserPrincipalName == "{aisha}" | order by TimeGenerated desc'},
                {"type": "IP", "value": ATTACKER_IP, "query": f'SigninLogs | where IPAddress == "{ATTACKER_IP}"'},
                {"type": "Inbox rule", "value": "..", "query": f'MailboxAuditLogs | where UserId == "{aisha}"'},
            ],
        },
        "comments": [],
        "sla": {"name": "High severity", "acknowledge_minutes": 15, "resolve_minutes": 60},
        "playbook": {"name": "Phishing and mailbox compromise triage", "steps": [
            {"id": "pb1", "text": "Find out how the attacker could have got in."},
            {"id": "pb2", "text": "Work out who received the lure and who acted on it."},
            {"id": "pb3", "text": "Check the sign-ins that followed, and from where."},
            {"id": "pb4", "text": "Look for mailbox changes: rules, forwarding, delegates."},
            {"id": "pb5", "text": "Find out what the attacker did with the access."},
            {"id": "pb6", "text": "Contain the account and protect other users."}]},
        "truth": {
            "classification": "TruePositive",
            "summary": f"A phishing email posing as a supplier invoice reached Aisha, Mei and Sam at 17:31. Aisha opened the "
                       f"link at 17:46 and logged in on a fake page that relayed her login to the real service, so the "
                       f"attacker's server at {ATTACKER_IP} signed in as her (she approved the MFA prompt herself) and "
                       f"captured her session. The evening shift closed that sign-in alert as a probable VPN. At 02:51 the "
                       f"attacker reused the stolen session token, created an inbox rule hiding mail about invoices, "
                       f"payments and banks, and at 03:04 emailed Mei from Aisha's account asking her to change the "
                       f"supplier's bank details. Sam's click was blocked. Correct outcome: True Positive; reset the "
                       f"password AND revoke sessions (a reset alone leaves the stolen token working), remove the rule, "
                       f"block the sender, warn Mei, and escalate.",
            "timeline": [
                {"time": "2026-12-09T17:31:08Z", "text": "Phishing email posing as Northgate Freight reaches three people."},
                {"time": "2026-12-09T17:46:51Z", "text": "Aisha opens the link."},
                {"time": "2026-12-09T17:47:30Z", "text": "Sign-in as Aisha from the attacker's server in Frankfurt, MFA approved by her."},
                {"time": "2026-12-09T18:02:10Z", "text": "Sam's click on the same link is blocked."},
                {"time": "2026-12-10T02:51:19Z", "text": "Attacker reuses the stolen session: no password or MFA needed."},
                {"time": "2026-12-10T02:58:40Z", "text": "Inbox rule hides mail about invoices, payments and banks."},
                {"time": "2026-12-10T03:04:12Z", "text": "Fraudulent 'updated bank details' email from Aisha's account to Mei."},
                {"time": "2026-12-10T03:08:12Z", "text": "Alert fires."}],
            "techniques": [
                {"id": "T1566.002", "name": "Phishing: Spearphishing Link"},
                {"id": "T1557", "name": "Adversary-in-the-Middle"},
                {"id": "T1550.004", "name": "Use Alternate Authentication Material: Web Session Cookie"},
                {"id": "T1564.008", "name": "Hide Artifacts: Email Hiding Rules"},
                {"id": "T1534", "name": "Internal Spearphishing"},
            ],
        },
        "checkpoints": [
            {"id": "cp_email", "task": "Identify the phishing email Aisha received",
             "finding": "A fake Northgate Freight invoice from a look-alike domain, with one link",
             "row_ids": ids["phish_aisha"] + ["m-07"],
             "why": "northgate-freight-invoices.example is not the supplier's real domain (northgatefreight.example).",
             "how": f'EmailEvents | where RecipientAddress == "{aisha}" | order by TimeGenerated desc',
             "how_alt": "Or: Sam Okoro's report of the same email in Mail."},
            {"id": "cp_click", "task": "Confirm whether Aisha opened the link",
             "finding": "Aisha's click on the phishing link was allowed at 17:46", "row_ids": ids["aisha_click"],
             "why": "An allowed click on a credential-phishing link is the moment the account was put at risk.",
             "how": f'UrlClickEvents | where AccountUpn == "{aisha}"'},
            {"id": "cp_aitm", "task": "Find the sign-in that followed the click",
             "finding": "40 seconds later, a sign-in as Aisha from Frankfurt with MFA completed", "row_ids": ids["aitm_signin"],
             "why": "A fake page relayed her login, so the attacker's server signed in and Aisha approved MFA herself. MFA did not stop it.",
             "how": f'SigninLogs | where UserPrincipalName == "{aisha}" and Country != "GB"'},
            {"id": "cp_replay", "task": "Find the attacker's sign-ins tonight",
             "finding": "Sign-ins at 02:51 and 03:03 satisfied by a token claim: a stolen session being reused",
             "row_ids": ids["token_replay"],
             "why": "'MFA requirement satisfied by claim in the token' with no password means a session token is being replayed; a password reset alone won't stop it.",
             "how": f'SigninLogs | where IPAddress == "{ATTACKER_IP}"'},
            {"id": "cp_rule", "task": "Find the mailbox change behind the alert",
             "finding": "An inbox rule named '..' hiding mail about invoices, payments and banks", "row_ids": ids["evil_rule"],
             "why": "Hiding replies about payments keeps the victim from noticing the fraud.",
             "how": f'MailboxAuditLogs | where UserId == "{aisha}"'},
            {"id": "cp_bec", "task": "Find out what the attacker did with the access",
             "finding": "An email from Aisha's account asking Mei to change the supplier's bank details",
             "row_ids": ids["bec_email"],
             "why": "This is the goal: redirect a real supplier payment to the attacker. Mei must be warned before she acts on it.",
             "how": f'EmailEvents | where SenderAddress == "{aisha}"'},
            {"id": "cp_scope", "task": "Check who else received the lure",
             "finding": "Mei and Sam got the same email; Sam's click was blocked", "row_ids": ids["phish_others"] + ids["sam_blocked"],
             "why": "Scoping tells you whether there is more than one compromised account.",
             "how": f'EmailEvents | where SenderAddress == "{PHISH_SENDER}"'},
        ],
        "decoys": [
            {"label": "The genuine Northgate Freight invoice", "row_ids": ids["real_invoice"],
             "why": "Sent from the supplier's real domain; it's what the phishing email imitated."},
            {"label": "Clara Voss's newsletter rule", "row_ids": ids["clara_rule"],
             "why": "An ordinary inbox rule created from the office; not every rule is malicious."},
            {"label": "Lena Marsh's out-of-office", "row_ids": ids["lena_autoreply"],
             "why": "A normal mailbox setting change, unrelated to this incident."},
            {"label": "Tom Bryce's failed sign-ins from Amsterdam", "row_ids": ids["tom_noise"],
             "why": "Known noise (INC-5521), unrelated to Aisha."},
        ],
        "responses": {
            "required": ["reset_password", "revoke_sessions", "remove_rule"],
            "recommended": ["block_sender", "notify_users", "escalate"],
            "harmful": {
                "isolate_host": "Aisha's laptop wasn't involved: the attacker used a stolen session from their own server. Isolating it doesn't remove them.",
            },
            "why": {
                "reset_password": "The attacker knows her password.",
                "revoke_sessions": "A stolen session token keeps working after a password reset until it is revoked.",
                "remove_rule": "Otherwise replies about the fraudulent payment stay hidden from Aisha.",
                "block_sender": "Stops more lures from the look-alike domain.",
                "notify_users": "Mei has a fraudulent bank-details request in her inbox.",
                "escalate": "Active payment fraud on a Finance account warrants the shift lead.",
            },
        },
        "feedback": {
            "TruePositive": "A real compromise with an attacker active tonight.",
            "BenignPositive": "Not benign: the rule was created from attacker infrastructure using a stolen session, and a fraudulent payment request followed.",
            "FalsePositive": "The rule fired on activity that really happened, and that activity was malicious: True Positive.",
        },
    }


def main():
    rng = random.Random(SEED)
    w = build_world(rng)
    story_lena(w)
    story_aisha(w)
    tables, ids = w.finish()

    mail = [
        {"id": "m-01", "from": "Ravi Menon", "to": "All staff", "time": "2026-12-08T09:12:00Z",
         "subject": "Halden & Rowe at the Lisbon Logistics Expo",
         "body": "Hi all,\n\nA quick note that Lena Marsh is representing us at the Lisbon Logistics Expo this week. "
                 "She flies out on Tuesday 9 December and is back on Friday. While she's away, Jon Hale is covering "
                 "her key accounts.\n\nGood luck, Lena!\nRavi"},
        {"id": "m-02", "from": "Security Awareness", "to": "All staff", "time": "2026-12-08T08:00:00Z",
         "subject": "Reminder: report suspicious emails",
         "body": "If an email asks you to log in, pay an invoice or open an attachment you didn't expect, use the Report "
                 "button. The SOC would rather check ten safe emails than miss one bad one."},
        {"id": "m-03", "from": "Warehouse Systems", "to": "All staff", "time": "2026-12-09T11:30:00Z",
         "subject": "Warehouse Portal maintenance, Sat 13 Dec 02:00-04:00",
         "body": "The Warehouse Portal will be unavailable during planned maintenance on Saturday 13 December between "
                 "02:00 and 04:00 UTC. Night shift: please use the paper fallback."},
        {"id": "m-04", "from": "Facilities", "to": "All staff", "time": "2026-12-09T16:00:00Z",
         "subject": "Night canteen closed this week",
         "body": "The night canteen is closed until Friday for repairs. Vending machines on floor 2 are stocked."},
        {"id": "m-05", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-09T21:40:00Z",
         "subject": "INC-5521: repeated sign-in failures for tom.bryce",
         "body": "Tom's old phone is still trying to sync mail with an expired password through his VPN app (exit node "
                 "in Amsterdam). We've asked him to remove the account from the phone. Expect failures from "
                 "198.51.100.200 until he does. Ticket stays open until then."},
        {"id": "m-06", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-10T02:28:00Z",
         "subject": "Shift handover, 10 Dec",
         "body": "Evening, night shift!\n\n- Quiet evening. One open alert (ALR-10442) came in just after 02:00; I didn't "
                 "get to it.\n- Known noise: Tom Bryce's old phone keeps failing sign-ins from Amsterdam. IT has it under "
                 "INC-5521; ignore it unless a sign-in succeeds.\n- Dev and Ellie are on the night warehouse shift, so "
                 "their sign-ins after midnight are normal.\n\nHave a good one,\nPriya"},
        {"id": "m-07", "from": "Phish Report", "to": "SOC team", "time": "2026-12-09T18:04:40Z",
         "subject": f"[User report] {PHISH_SUBJECT}",
         "body": f"Reported by: Sam Okoro\nOriginal sender: Northgate Freight Accounts <{PHISH_SENDER}>\n"
                 f"Link in message: {PHISH_URL}\n\nUser comment: \"We don't usually get invoices in HR. Looks off?\"\n\n"
                 "Status: awaiting analyst review"},
        {"id": "m-08", "from": "HR", "to": "All staff", "time": "2026-12-09T09:00:00Z",
         "subject": "December payroll date",
         "body": "December salaries will be paid on Friday 19 December because of the holidays."},
    ]

    shift = {
        "format_version": 4,
        "id": "shift01",
        "title": "Night shift, Thu 10 Dec",
        "company": "Halden & Rowe (placeholder name)",
        "analyst": "j.doe",
        "shift_clock": "2026-12-10T02:31:00Z",
        "queue": [
            {"id": "ALR-10440", "title": "Malware detected: EICAR test file", "severity": "Low", "status": "Closed",
             "owner": "Priya Shah", "created": "2026-12-09T23:52:10Z", "classification": "BenignPositive",
             "note": "IT testing the antivirus on KIOSK-WH01."},
            {"id": "ALR-10439", "title": "Multiple failed sign-ins: tom.bryce", "severity": "Low", "status": "Closed",
             "owner": "Priya Shah", "created": "2026-12-09T22:35:41Z", "classification": "BenignPositive",
             "note": "Old phone retrying an expired password. Tracked in INC-5521."},
            {"id": "ALR-10437", "title": "Mass download from SharePoint", "severity": "Medium", "status": "Closed",
             "owner": "Priya Shah", "created": "2026-12-09T19:20:03Z", "classification": "BenignPositive",
             "note": "Quarter-end export by Finance, confirmed with Aisha Karim."},
            {"id": "ALR-10435", "title": "Sign-in from a country not seen: aisha.karim", "severity": "Medium",
             "status": "Closed", "owner": "Priya Shah", "created": "2026-12-09T17:47:31Z",
             "classification": "BenignPositive", "note": "Frankfurt sign-in. User didn't answer; probably a VPN. Closing."},
        ],
        "mail": mail,
        "tables": {
            "SigninLogs": {"description": "One row per sign-in attempt to company apps.",
                           "columns": ["TimeGenerated", "UserPrincipalName", "AppDisplayName", "IPAddress", "City",
                                       "Country", "DeviceName", "DeviceId", "ResultType", "ResultDescription", "MfaDetail"],
                           "summary_columns": ["TimeGenerated", "UserPrincipalName", "IPAddress", "City", "DeviceName", "MfaDetail"]},
            "Devices": {"description": "Company-managed devices and their compliance state.",
                        "columns": ["DeviceId", "DeviceName", "Owner", "OS", "Compliant", "EnrolledOn"],
                        "summary_columns": ["DeviceName", "Owner", "Compliant", "OS"]},
            "TravelRequests": {"description": "Business travel requests from the HR system.",
                               "columns": ["RequestId", "Employee", "Destination", "DepartDate", "ReturnDate", "Status", "ApprovedBy"],
                               "summary_columns": ["RequestId", "Employee", "Destination", "DepartDate", "ReturnDate", "Status"]},
            "EmailEvents": {"description": "One row per email delivered to or sent from company mailboxes.",
                            "columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject", "DeliveryAction", "UrlCount"],
                            "summary_columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject"]},
            "UrlClickEvents": {"description": "Clicks on links in email, with the safe-links verdict.",
                               "columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"],
                               "summary_columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"]},
            "MailboxAuditLogs": {"description": "Changes to mailbox settings: rules, permissions, auto-replies.",
                                 "columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"],
                                 "summary_columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"]},
        },
        "incidents": [incident_lena(ids), incident_aisha(ids)],
    }
    for name, t in shift["tables"].items():
        t["rows"] = tables[name]

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(shift, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {OUT}", {n: len(t["rows"]) for n, t in shift["tables"].items()})


if __name__ == "__main__":
    main()
