#!/usr/bin/env python3
"""Builds the campaign: data/campaign.json and one shift file per playable night.

One seeded World (company, staff, devices, sign-ins, email, URL clicks, mailbox audit
logs, travel requests, the IT change calendar) covers the whole week. Each night's file
holds the rows logged before that night's shift ends (the game hides rows newer than the
shift clock), plus that night's incidents, mail, Morgan's lines and Dev's dialogue.

Incidents, mail, queue items and lines can depend on flags carried over from earlier
nights: "if": flag (only with it) or "unless": flag (only without it). Incidents set
flags through "carry" rules evaluated when they are closed.

  Night 1  Thu 10 Dec  ALR-10442  Lena Marsh signs in from Lisbon        Benign Positive
                       ALR-10443  Dev Chauhan "in Iceland"               False Positive
  Night 2  Fri 11 Dec  ALR-10469  Tom Bryce's old phone (Low)            Benign Positive
                       ALR-10471  Aisha Karim's inbox rule (High)        True Positive
                       ALR-10473  Owen Pryce grants mailbox access (Low) Benign Positive
                       ALR-10474  Nadia Ferreira "in Iceland"            False Positive
                                  (only if the rule was not tuned on night 1)
  Nights 3-5           not built yet.

Seeded, so the output is identical on every run; CI checks the committed files match.
All people, companies and domains are fictional (.example). IP addresses come from the
RFC 5737 documentation ranges. MITRE ATT&CK IDs are from memory: verify before release.
"""
import json
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

SEED = 1001
DOMAIN = "haldenrowe.example"
ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "data" / "shifts"
CAMPAIGN = ROOT / "data" / "campaign.json"
FORMAT_VERSION = 5

APPS = ["Outlook", "Teams", "SharePoint", "Warehouse Portal"]
D8 = datetime(2026, 12, 8, tzinfo=timezone.utc)
D9 = D8 + timedelta(days=1)
D10 = D8 + timedelta(days=2)
D11 = D8 + timedelta(days=3)

# The office's internet line changes at 03:00 on 10 December (change CHG-2196). The old
# address is a trusted network (no MFA prompt); the new one is not trusted yet, and the
# location database wrongly places it in Iceland.
OFFICE_IP = "203.0.113.10"
NEW_OFFICE_IP = "203.0.113.80"
LINE_SWITCH = D10 + timedelta(hours=3)
LINE_BACK = D10 + timedelta(hours=3, minutes=15)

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
TOM_PHONE_IP = "198.51.100.200"

# Night shift: clock starts at 02:31 and the day shift takes over at 08:30.
NIGHTS = [
    {"id": "night1", "number": 1, "date": "Thu 10 Dec", "day": D10, "title": "Orientation",
     "teaser": "Your first night. Two alerts from the same detection rule: find out what really happened behind each one."},
    {"id": "night2", "number": 2, "date": "Fri 11 Dec", "day": D11, "title": "Quarter-end",
     "teaser": "New tonight: a High-severity incident, and Low alerts competing for your time."},
]
LATER_NIGHTS = [(3, "Sat 12 Dec"), (4, "Sun 13 Dec"), (5, "Mon 14 Dec")]

SUSPICIOUS_SIGNIN_PLAYBOOK = {"name": "Suspicious sign-in triage", "steps": [
    {"id": "pb1", "text": "Find the raw sign-in event behind the alert."},
    {"id": "pb2", "text": "Compare it with the user's normal sign-in pattern."},
    {"id": "pb3", "text": "Check whether the device is known and trusted."},
    {"id": "pb4", "text": "Look for a legitimate reason for the activity."},
    {"id": "pb5", "text": "Look for signs of password guessing or attacker follow-up."},
    {"id": "pb6", "text": "Decide on a proportionate response."}]}
CHANGE_PLAYBOOK = {"name": "Privileged change triage", "steps": [
    {"id": "pb1", "text": "Find exactly what was changed, and by which account."},
    {"id": "pb2", "text": "Check that the account was used by its owner (device, location, MFA)."},
    {"id": "pb3", "text": "Check whether the change was requested and approved."},
    {"id": "pb4", "text": "Decide on a proportionate response."}]}
MEDIUM_SLA = {"name": "Medium severity", "acknowledge_minutes": 30, "resolve_minutes": 120}
HIGH_SLA = {"name": "High severity", "acknowledge_minutes": 15, "resolve_minutes": 60}
LOW_SLA = {"name": "Low severity", "acknowledge_minutes": 60, "resolve_minutes": 240}
CONTAINMENT = ["reset_password", "revoke_sessions", "disable_account"]


def upn(short):
    return f"{short}@{DOMAIN}"


def iso(dt):
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def office_net(dt):
    """(ip, city, country) of the office's internet line at time dt."""
    if dt < LINE_SWITCH:
        return OFFICE_IP, "Manchester", "GB"
    return NEW_OFFICE_IP, "Reykjavik", "IS"


class World:
    """Collects table rows. A row may carry a '_tag' so stories can find its id later."""

    def __init__(self, rng):
        self.rng = rng
        self.tables = {}
        self.home_ip = {s: f"198.51.100.{20 + i}" for i, (s, *_r) in enumerate(STAFF)}
        self.device_of = {}
        self.kiosk = None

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

    def office_signin(self, dt, short, app, device=None, tag=None):
        ip, city, country = office_net(dt)
        return self.signin(dt, short, app, ip, city, country, device=device, tag=tag)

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
        prefixes = {"SigninLogs": "si", "Devices": "dv", "TravelRequests": "tr", "EmailEvents": "em",
                    "UrlClickEvents": "uc", "MailboxAuditLogs": "au", "ChangeRequests": "ch"}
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


def in_window(dt, windows):
    return any(a <= dt < b for a, b in windows)


def build_world(rng):
    w = World(rng)
    # Devices.
    tags = {"jon.hale": "jon_device", "lena.marsh": "lena_device", "owen.pryce": "owen_device"}
    for idx, (short, *_r) in enumerate(STAFF):
        initials = "".join(p[0] for p in short.split(".")).upper()
        name = f"LAPTOP-{initials}{idx + 1:02d}"
        dev_id = f"dvc-{rng.getrandbits(32):08x}"
        w.device_of[short] = (name, dev_id)
        w.add("Devices", {"DeviceId": dev_id, "DeviceName": name, "Owner": upn(short),
                          "OS": rng.choice(["Windows 11 23H2", "Windows 11 24H2"]),
                          "Compliant": short != "jon.hale",  # Jon missed an update; unrelated.
                          "EnrolledOn": f"2025-{rng.randint(1, 12):02d}-{rng.randint(1, 28):02d}"},
              tag=tags.get(short))
    kiosk_id = f"dvc-{rng.getrandbits(32):08x}"
    w.kiosk = ("KIOSK-WH01", kiosk_id)
    w.add("Devices", {"DeviceId": kiosk_id, "DeviceName": "KIOSK-WH01", "Owner": upn("dev.chauhan"),
                      "OS": "Windows 11 IoT", "Compliant": True, "EnrolledOn": "2024-03-02"}, tag="kiosk_device")

    # Daytime sign-ins, 8-10 December. On the 10th Lena is at the expo in Lisbon and
    # Nadia has a day off; everyone in the office is on the new internet line.
    for day in range(3):
        base = D8 + timedelta(days=day)
        for short in DAY_STAFF:
            if short == "nadia.ferreira" and day == 2:
                continue
            latest = 12.0 if (short == "lena.marsh" and day == 1) else 18.5  # Lena leaves for her flight.
            for _ in range(rng.randint(3, 6)):
                t = base + timedelta(hours=rng.uniform(7.5, latest))
                app = rng.choice(APPS)
                if short == "lena.marsh" and day == 2:
                    w.signin(t, short, app, LISBON_IP, "Lisbon", "PT", tag="lena_lisbon_day")
                    continue
                tag = {"lena.marsh": "lena_gb", "tom.bryce": "tom_normal"}.get(short)
                if rng.random() < 0.7:
                    w.office_signin(t, short, app, tag=tag)
                else:
                    w.signin(t, short, app, w.home_ip[short], "Manchester", "GB", tag=tag)

    # Night staff sign in late; that is normal for them. The stories below add the rows
    # around the internet line switch, so random ones keep clear of it.
    quiet = [(D10 + timedelta(hours=2, minutes=40), D10 + timedelta(hours=3, minutes=35)),
             (D11 + timedelta(hours=3, minutes=45), D11 + timedelta(hours=4, minutes=40))]
    for start in [D8 + timedelta(hours=21), D9 + timedelta(hours=21), D10 + timedelta(hours=21)]:
        for short in ["dev.chauhan", "ellie.ward"]:
            for _ in range(rng.randint(4, 6)):
                t = start + timedelta(hours=rng.uniform(0, 8.0))
                if in_window(t, quiet):
                    continue
                device = w.kiosk if (short == "dev.chauhan" and rng.random() < 0.5) else None
                app = rng.choice(["Warehouse Portal", "Teams", "Outlook"])
                w.office_signin(t, short, app, device=device, tag="newip_night" if t >= LINE_SWITCH else None)

    # Known noise: Tom's old phone retrying an expired password through a VPN exit.
    t = D9 + timedelta(hours=22, minutes=3)
    while t < D11 + timedelta(hours=6):
        w.signin(t, "tom.bryce", "Exchange ActiveSync", TOM_PHONE_IP, "Amsterdam", "NL",
                 result=50126, device=("(unregistered)", ""), tag="tom_noise")
        t += timedelta(minutes=30, seconds=rng.randint(-40, 40))

    # Ordinary email traffic and clicks.
    externals = ["news@logistics-weekly.example", "noreply@payroll-portal.example",
                 "orders@harbourline.example", REAL_SUPPLIER, "events@freight-forum.example"]
    subjects = ["Weekly route plan", "Re: delivery slot change", "Payroll reminder", "Customer escalation",
                "Minutes: ops stand-up", "Re: pallet count", "Quarter-end checklist", "Fleet maintenance window",
                "Re: customs paperwork", "Lunch & learn: Excel tips"]
    for day in range(3):
        base = D8 + timedelta(days=day)
        for _ in range(22):
            t = base + timedelta(hours=rng.uniform(7.0, 18.0))
            if rng.random() < 0.6:
                sender = upn(rng.choice(DAY_STAFF))
            else:
                sender = rng.choice(externals[:3] + externals[4:])
            w.email(t, sender, upn(rng.choice(DAY_STAFF)), rng.choice(subjects), urls=rng.choice([0, 0, 1, 2]))
    for _ in range(14):
        t = D8 + timedelta(hours=rng.uniform(8, 66))
        w.click(t, rng.choice(DAY_STAFF), rng.choice([
            "https://intranet.haldenrowe.example/routes", "https://www.logistics-weekly.example/issue/412",
            "https://payroll-portal.example/payslips", "https://harbourline.example/track"]), "ClickAllowed")

    # Ordinary mailbox changes (one of them is a harmless inbox rule).
    w.audit(D8 + timedelta(hours=11, minutes=20), "clara.voss", "New-InboxRule", OFFICE_IP,
            "Name: 'Newsletters'; FromAddressContainsWords: news@; MoveToFolder: Newsletters", tag="clara_rule")
    w.audit(D8 + timedelta(hours=14, minutes=5), "owen.pryce", "Add-MailboxPermission", OFFICE_IP,
            "Grant FullAccess on shared mailbox dispatch@ to ellie.ward", tag="owen_old_grant")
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


# The IT change calendar. Status depends on the night it is read.
CHANGES = [
    ("CHG-2188", "Patch the Warehouse Portal servers", "owen.pryce", "2026-12-06T22:00:00Z", "2026-12-06T23:30:00Z",
     "Monthly security updates.", None),
    ("CHG-2196", "Move the Manchester office to the new internet line", "owen.pryce", "2026-12-10T03:00:00Z",
     "2026-12-10T03:15:00Z",
     f"Second provider's line goes live. The office's public address changes from {OFFICE_IP} to {NEW_OFFICE_IP}. "
     "Expect a short outage.", "chg_2196"),
    ("CHG-2201", "Warehouse Portal maintenance", "warehouse.systems", "2026-12-13T02:00:00Z", "2026-12-13T04:00:00Z",
     "Planned maintenance. Night shift uses the paper fallback.", None),
    ("CHG-2207", "Give night dispatch access to the nightdesk@ shared mailbox", "owen.pryce", "2026-12-11T03:30:00Z",
     "2026-12-11T04:30:00Z",
     "Requested by Ellie Ward for the new night dispatch rota. Done remotely by the IT on-call admin.", "chg_2207"),
    ("CHG-2210", "Replace the dispatch printer", "facilities", "2026-12-15T09:00:00Z", "2026-12-15T10:00:00Z",
     "Old printer keeps jamming.", None),
]


def change_rows(now):
    rows, tags = [], {}
    for i, (cid, title, owner, start, end, details, tag) in enumerate(CHANGES):
        if end <= now:
            status = "Completed"
        elif cid == "CHG-2210":
            status = "Pending"
        else:
            status = "Approved"
        row = {"ChangeId": cid, "Title": title, "Owner": upn(owner), "WindowStart": start, "WindowEnd": end,
               "Status": status, "Details": details, "_id": f"ch-{i + 1:03d}"}
        rows.append(row)
        if tag:
            tags[tag] = [row["_id"]]
    return rows, tags


# --- Night 1 stories ---------------------------------------------------------------------

def story_lena(w):
    """Lena signs in from Lisbon on her own laptop after one typo. Benign."""
    dev = w.device_of["lena.marsh"]
    w.signin(D9 + timedelta(hours=13, minutes=48), "lena.marsh", "Outlook", w.home_ip["lena.marsh"], "Manchester", "GB", device=dev, tag="lena_gb")
    w.signin(D9 + timedelta(hours=16, minutes=2), "lena.marsh", "Teams", w.home_ip["lena.marsh"], "Manchester", "GB", device=dev, tag="lena_gb")
    w.signin(D10 + timedelta(hours=2, minutes=12, seconds=5), "lena.marsh", "Outlook", LISBON_IP, "Lisbon", "PT", result=50126, device=dev, tag="lena_typo")
    w.signin(D10 + timedelta(hours=2, minutes=14, seconds=37), "lena.marsh", "Outlook", LISBON_IP, "Lisbon", "PT", device=dev, tag="lena_alert")
    w.signin(D10 + timedelta(hours=2, minutes=19, seconds=50), "lena.marsh", "Warehouse Portal", LISBON_IP, "Lisbon", "PT", device=dev, tag="lena_portal")


def story_new_line(w):
    """The office moves to a new internet line at 03:00 and the location database places
    the new address in Iceland. Dev and Ellie never leave the warehouse."""
    at = lambda h, m, s: D10 + timedelta(hours=h, minutes=m, seconds=s)
    w.office_signin(at(2, 47, 12), "dev.chauhan", "Warehouse Portal", device=w.kiosk, tag="dev_before")
    w.office_signin(at(2, 52, 30), "ellie.ward", "Outlook", tag="ellie_before")
    w.office_signin(at(3, 16, 40), "dev.chauhan", "Warehouse Portal", device=w.kiosk, tag="dev_alert")
    w.office_signin(at(3, 18, 5), "ellie.ward", "Outlook", tag="ellie_same_ip")
    w.office_signin(at(3, 24, 51), "dev.chauhan", "Teams", device=w.kiosk, tag="newip_n1")
    w.office_signin(at(3, 29, 14), "ellie.ward", "Warehouse Portal", tag="newip_n1")


# --- Night 2 stories ---------------------------------------------------------------------

def story_aisha(w):
    """Credential phishing through an attacker-in-the-middle page, then token replay at
    night, an inbox rule to hide replies, and a fraudulent payment request."""
    no_device = ("(unregistered)", "")
    # The genuine supplier's invoice the same morning (decoy).
    w.email(D10 + timedelta(hours=10, minutes=12), REAL_SUPPLIER, upn("aisha.karim"),
            "Invoice INV-88190 for November", urls=1, tag="real_invoice")
    # The phishing email to three people.
    for short in ["aisha.karim", "mei.tanaka", "sam.okoro"]:
        w.email(D10 + timedelta(hours=17, minutes=31, seconds=8), PHISH_SENDER, upn(short), PHISH_SUBJECT,
                urls=1, tag="phish_aisha" if short == "aisha.karim" else "phish_others")
    w.click(D10 + timedelta(hours=17, minutes=46, seconds=51), "aisha.karim", PHISH_URL, "ClickAllowed", tag="aisha_click")
    w.click(D10 + timedelta(hours=18, minutes=2, seconds=10), "sam.okoro", PHISH_URL, "ClickBlocked", tag="sam_blocked")
    # The fake page relays her login, so the attacker's server signs in and she approves MFA.
    w.signin(D10 + timedelta(hours=17, minutes=47, seconds=30), "aisha.karim", "Outlook", ATTACKER_IP, "Frankfurt", "DE",
             device=no_device, tag="aitm_signin")
    # Overnight the attacker reuses the stolen session token: no password, no MFA prompt.
    for minutes, app in [(51, "Outlook"), (63, "Exchange Online")]:
        w.signin(D11 + timedelta(hours=2, minutes=minutes, seconds=19), "aisha.karim", app, ATTACKER_IP, "Frankfurt", "DE",
                 mfa="MFA requirement satisfied by claim in the token", device=no_device, tag="token_replay")
    w.audit(D11 + timedelta(hours=2, minutes=58, seconds=40), "aisha.karim", "New-InboxRule", ATTACKER_IP,
            "Name: '..'; SubjectOrBodyContainsWords: invoice, payment, bank; MoveToFolder: RSS Feeds; MarkAsRead: True",
            tag="evil_rule")
    w.email(D11 + timedelta(hours=3, minutes=4, seconds=12), upn("aisha.karim"), upn("mei.tanaka"),
            "Re: Northgate Freight - updated bank details", tag="bec_email")


def story_tom(w):
    """The failure that tips Tom's noise over the alert threshold just before handover."""
    w.signin(D11 + timedelta(hours=2, minutes=23, seconds=41), "tom.bryce", "Exchange ActiveSync", TOM_PHONE_IP,
             "Amsterdam", "NL", result=50126, device=("(unregistered)", ""), tag="tom_noise")


def story_owen(w):
    """Owen, the IT admin on call, does an approved change from home at night."""
    w.signin(D11 + timedelta(hours=3, minutes=41, seconds=20), "owen.pryce", "Exchange admin center",
             w.home_ip["owen.pryce"], "Manchester", "GB", tag="owen_signin")
    w.audit(D11 + timedelta(hours=3, minutes=47, seconds=5), "owen.pryce", "Add-MailboxPermission",
            w.home_ip["owen.pryce"], "Grant FullAccess on shared mailbox nightdesk@ to ellie.ward", tag="owen_grant")


def story_nadia(w):
    """Nadia comes in early on the 11th; her first sign-in on the new office line."""
    at = lambda h, m, s: D11 + timedelta(hours=h, minutes=m, seconds=s)
    w.office_signin(at(3, 55, 10), "ellie.ward", "Outlook", tag="newip_n2")
    w.office_signin(at(4, 12, 33), "dev.chauhan", "Warehouse Portal", device=w.kiosk, tag="newip_n2")
    w.office_signin(at(4, 30, 55), "nadia.ferreira", "Outlook", tag="nadia_alert")


# --- Incidents -----------------------------------------------------------------------------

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
        "sla": MEDIUM_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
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
        "lead_reactions": [
            {"when": {"picked": "disable_account"},
             "text": "Lena just messaged my personal phone from Lisbon: her account's disabled and she's presenting in five hours. Was that necessary? Re-enabling it."},
            {"when": {"picked_any": ["reset_password", "revoke_sessions"]},
             "text": "Lena's been kicked out of everything mid-trip. Her travel was approved; next time check that before resetting."},
            {"when": {"picked": "escalate"},
             "text": "You paged me at 3 am for approved business travel? It's fine, but check travel and devices before you call."},
            {"when": {"correct": False},
             "text": "You closed Lena's alert as {chosen}? Her trip was approved and it was her own laptop. Worth a second look in the morning."},
            {"when": {}, "text": "Saw ALR-10442 closed as legitimate travel. Nice and tidy."},
        ],
        "carry": [
            {"when": {"picked_any": CONTAINMENT}, "set": "lena_locked_out",
             "note": "Lena was locked out of her account during the expo. Her manager will have questions."},
        ],
    }


def incident_new_line(ids):
    dev, ellie = upn("dev.chauhan"), upn("ellie.ward")
    return {
        "id": "ALR-10443",
        "arrives_at": "2026-12-10T03:19:40Z",
        "title": "Night sign-in from Iceland",
        "alert": {
            "id": "ALR-10443", "rule": "Sign-in from a country not seen for this user in 30 days",
            "severity": "Medium", "time": "2026-12-10T03:19:40Z", "user": dev, "host": "KIOSK-WH01",
            "summary": "Successful sign-in to Warehouse Portal from Reykjavik, Iceland (IS). This user's sign-ins in the "
                       "last 30 days were all from Great Britain (GB). A similar alert for ellie.ward was grouped "
                       "into this incident.",
            "entities": [
                {"type": "Account", "value": dev, "query": f'SigninLogs | where UserPrincipalName == "{dev}" | order by TimeGenerated desc'},
                {"type": "Account", "value": ellie, "query": f'SigninLogs | where UserPrincipalName == "{ellie}" | order by TimeGenerated desc'},
                {"type": "Host", "value": "KIOSK-WH01", "query": 'Devices | where DeviceName == "KIOSK-WH01"'},
                {"type": "IP", "value": NEW_OFFICE_IP, "query": f'SigninLogs | where IPAddress == "{NEW_OFFICE_IP}"'},
            ],
        },
        "comments": [],
        "sla": MEDIUM_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
        "truth": {
            "classification": "FalsePositive",
            "summary": f"At 03:00 IT moved the Manchester office to a new internet line (CHG-2196). The location database "
                       f"still places the new address, {NEW_OFFICE_IP}, in Reykjavik, Iceland. Dev never left the "
                       f"warehouse: he signed in from the office at 02:47 and again from the same kiosk at 03:16, and "
                       f"Ellie appears on the same address two minutes later. The alert describes a sign-in from Iceland "
                       f"that never happened, because the location data was wrong. Correct outcome: False Positive, no "
                       f"containment; ask for the rule to be tuned so the new office address counts as a known location.",
            "timeline": [
                {"time": "2026-12-09T15:10:00Z", "text": "IT announces the move to a new internet line (CHG-2196)."},
                {"time": "2026-12-10T02:47:12Z", "text": "Dev signs in on the warehouse kiosk from the old office address, in Manchester."},
                {"time": "2026-12-10T03:00:00Z", "text": "The office switches lines; connections drop for about 15 minutes."},
                {"time": "2026-12-10T03:16:40Z", "text": f"Dev signs in again on the same kiosk, now from {NEW_OFFICE_IP}, which the location database places in Iceland."},
                {"time": "2026-12-10T03:18:05Z", "text": "Ellie signs in from the same address."},
                {"time": "2026-12-10T03:19:40Z", "text": "Alert fires, with Ellie's matching alert grouped in."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_alert", "task": "Find the sign-in that triggered the alert",
             "finding": f"Dev's sign-in on the warehouse kiosk at 03:16 from {NEW_OFFICE_IP}, placed in Reykjavik",
             "row_ids": ids["dev_alert"], "why": "Start from the raw event: the user, the device and the address behind the alert.",
             "how": f'SigninLogs | where UserPrincipalName == "{dev}" and Country == "IS"'},
            {"id": "cp_before", "task": "Check where the user was just before",
             "finding": "Half an hour earlier, Dev signed in from the office in Manchester on the same kiosk",
             "row_ids": ids["dev_before"],
             "why": "Manchester at 02:47 and Iceland at 03:16, on a kiosk that stays in the warehouse: nobody travels that fast. Something is wrong with the location, not with Dev.",
             "how": f'SigninLogs | where UserPrincipalName == "{dev}" | order by TimeGenerated desc'},
            {"id": "cp_scope", "task": "Check who else is using that address",
             "finding": "Ellie signed in from the same address two minutes later, after signing in from the office before it",
             "row_ids": ids["ellie_same_ip"] + ids["newip_n1"],
             "why": "Two night-shift staff 'in Iceland' at the same moment, both on office devices: the address belongs to the office.",
             "how": f'SigninLogs | where IPAddress == "{NEW_OFFICE_IP}"'},
            {"id": "cp_change", "task": "Find out why the office's address changed",
             "finding": f"IT moved the office to a new internet line at 03:00 (CHG-2196): new address {NEW_OFFICE_IP}",
             "row_ids": ids["chg_2196"] + ["m-08"],
             "why": "The new address is so new that the location database still places it in Iceland. The rule trusted that wrong location.",
             "how": 'ChangeRequests | where Title contains "internet"',
             "how_alt": "Or: the IT Service Desk's network change notice in Mail."},
        ],
        "decoys": [
            {"label": "Lena Marsh's sign-ins from Lisbon", "row_ids": ids["lena_alert"] + ids["lena_typo"] + ids["lena_portal"],
             "why": "A different user and a different alert (ALR-10442)."},
            {"label": "Tom Bryce's failed sign-ins from Amsterdam", "row_ids": ids["tom_noise"],
             "why": "Known noise (INC-5521), unrelated to the warehouse."},
        ],
        "responses": {
            "required": [],
            "recommended": ["tune_rule"],
            "none_needed": True,
            "harmful": {
                "reset_password": "Dev did nothing wrong; a reset at 3 am locks the warehouse supervisor out.",
                "revoke_sessions": "Signs the night warehouse staff out for a location glitch.",
                "disable_account": "Locks the night warehouse supervisor out before the 4 am trucks arrive.",
                "isolate_host": "Cuts the warehouse kiosk off the network for a location glitch.",
                "escalate": "Pages the shift lead at 3 am for a location database problem.",
            },
            "why": {
                "tune_rule": "Until the new office address is a known location, the rule fires for everyone who signs in at the office.",
            },
        },
        "feedback": {
            "TruePositive": "Nothing malicious happened: two warehouse staff on office devices, a planned network change, and a location database that's out of date.",
            "BenignPositive": "Benign Positive would mean Dev really signed in from Iceland and it was fine. He didn't: the location was wrong, so the rule fired on something that never happened. That's a False Positive.",
            "FalsePositive": "The location data was wrong, so the alert described a sign-in that never happened.",
        },
        "lead_reactions": [
            {"when": {"picked_any": CONTAINMENT},
             "text": "Dev's just rung me: he's locked out of the warehouse kiosk and the 4 am trucks are waiting. For a location glitch? Undoing it."},
            {"when": {"chosen": "TruePositive"},
             "text": "A True Positive? Dev was standing in the warehouse. That address is our new internet line; the location database is wrong."},
            {"when": {"chosen": "BenignPositive"},
             "text": "Close, but Dev never went to Iceland. The location was wrong, so the rule fired on something that didn't happen: that's a False Positive."},
            {"when": {"picked": "tune_rule"},
             "text": "Good catch on the new office line, and thanks for asking detection engineering to tune the rule. That'll save the day shift a pile of alerts."},
            {"when": {},
             "text": "Right call on the Iceland alert. Next time, ask for the rule to be tuned too, or it'll keep firing for everyone in the office."},
        ],
        "carry": [
            {"when": {"picked": "tune_rule"}, "set": "geo_rule_tuned", "clear": ["geo_rule_untuned"],
             "note": "You asked detection engineering to tune the 'new country' rule for the office's new address."},
            {"when": {"not_picked": "tune_rule"}, "set": "geo_rule_untuned",
             "note": "Nobody asked for the 'new country' rule to be tuned: it still thinks the office is in Iceland."},
            {"when": {"picked_any": CONTAINMENT}, "set": "dev_locked_out",
             "note": "Dev was locked out of the warehouse kiosk while the 4 am trucks waited."},
        ],
    }


def incident_tom(ids, tables):
    tom = upn("tom.bryce")
    alert_time = "2026-12-11T02:24:10Z"
    times = {r["_id"]: r["TimeGenerated"] for r in tables["SigninLogs"]}
    failures = [i for i in ids["tom_noise"] if times[i] <= alert_time]
    recent = [i for i in failures if times[i] >= "2026-12-10T23:24:10Z"]
    return {
        "id": "ALR-10469",
        "arrives_at": alert_time,
        "title": "Failed sign-ins for the fleet coordinator",
        "alert": {
            "id": "ALR-10469", "rule": "Multiple failed sign-ins for one user",
            "severity": "Low", "time": alert_time, "user": tom, "host": "-",
            "summary": f"{len(recent)} failed sign-ins for {tom} in the last 3 hours from {TOM_PHONE_IP} "
                       "(Amsterdam, NL) via Exchange ActiveSync.",
            "entities": [
                {"type": "Account", "value": tom, "query": f'SigninLogs | where UserPrincipalName == "{tom}" | order by TimeGenerated desc'},
                {"type": "IP", "value": TOM_PHONE_IP, "query": f'SigninLogs | where IPAddress == "{TOM_PHONE_IP}"'},
            ],
        },
        "comments": [{"author": "Priya Shah (evening shift)", "time": "2026-12-11T02:27:00Z",
                      "text": "Came in just before handover, didn't get to it."}],
        "sla": LOW_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
        "truth": {
            "classification": "BenignPositive",
            "summary": f"Tom Bryce's old phone is still trying to sync his mail with an expired password through his VPN "
                       f"app's exit node in Amsterdam ({TOM_PHONE_IP}), every half hour, as it has since Wednesday night. "
                       f"IT tracks it as INC-5521. None of those attempts succeeded, and Tom's real sign-ins on his own "
                       f"laptop work normally. The rule fired correctly on failures that really happened, but they are "
                       f"harmless: Benign Positive, no action.",
            "timeline": [
                {"time": "2026-12-09T21:40:00Z", "text": "IT opens INC-5521 for Tom's old phone."},
                {"time": "2026-12-09T22:03:00Z", "text": "The phone starts failing every half hour from Amsterdam."},
                {"time": alert_time, "text": "Enough failures in three hours for the alert to fire."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_failures", "task": "Look at the failed sign-ins behind the alert",
             "finding": "An unregistered device failing every half hour with a wrong password, always from the same Amsterdam address over Exchange ActiveSync",
             "row_ids": failures,
             "why": "A steady, machine-like rhythm from one device looks like a misconfigured app, not a person guessing passwords.",
             "how": f'SigninLogs | where UserPrincipalName == "{tom}" and ResultType != 0'},
            {"id": "cp_known", "task": "Check whether this is already known",
             "finding": "IT already tracks it as INC-5521: Tom's old phone retrying an expired password",
             "row_ids": ["m-05"],
             "why": "Known issues are why handovers and tickets exist: check them before you start from scratch.",
             "how_mail": "Mail: 'INC-5521: repeated sign-in failures for tom.bryce' from the IT Service Desk, or Priya's handover."},
            {"id": "cp_normal", "task": "Check Tom's own sign-ins",
             "finding": "Tom's real sign-ins, on his own laptop from the office or home, succeed as usual",
             "row_ids": ids["tom_normal"],
             "why": "His account works normally from his own device; only the old phone fails, and none of its attempts got in.",
             "how": f'SigninLogs | where UserPrincipalName == "{tom}" and ResultType == 0'},
        ],
        "decoys": [
            {"label": "Lena Marsh's single typo on Thursday", "row_ids": ids["lena_typo"],
             "why": "Another user's one-off failed sign-in, unrelated."},
            {"label": "Jon Hale's non-compliant laptop", "row_ids": ids["jon_device"],
             "why": "Nothing to do with Tom's phone."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "reset_password": "Tom's password isn't the problem: the old phone has an expired one stored.",
                "revoke_sessions": "Signs Tom out of everything for a phone issue IT already tracks.",
                "disable_account": "Locks the fleet coordinator out for a known phone issue.",
                "isolate_host": "Tom's laptop isn't involved.",
                "escalate": "Known noise, tracked in INC-5521: no need to page the shift lead.",
            },
        },
        "feedback": {
            "TruePositive": "Not an attack: the same old phone, the same expired password, the same Amsterdam VPN exit, and IT already tracks it.",
            "BenignPositive": "The failures really happened and match the rule, but they're harmless: Tom's old phone.",
            "FalsePositive": "The failures really happened, so the rule worked. Real but harmless activity is Benign Positive.",
        },
        "lead_reactions": [
            {"when": {"picked_any": CONTAINMENT + ["isolate_host"]},
             "text": "You locked Tom out over his old phone? That's INC-5521, it's in the handover. Undoing it."},
            {"when": {"picked": "escalate"},
             "text": "You paged me for Tom's phone? It's in Priya's handover and in INC-5521."},
            {"when": {"chosen": "TruePositive"},
             "text": "Tom's phone isn't an attack: same Amsterdam address, same expired password, tracked in INC-5521."},
            {"when": {"chosen": "FalsePositive"},
             "text": "Tom's failures really happened, they're just harmless: that's Benign Positive, not False Positive."},
            {"when": {}, "text": "Tom's phone again. Quick close, good: that's how you keep a queue moving."},
        ],
        "carry": [],
    }


def incident_aisha(ids):
    aisha = upn("aisha.karim")
    return {
        "id": "ALR-10471",
        "arrives_at": "2026-12-11T03:08:12Z",
        "title": "Inbox rule after an unfamiliar sign-in",
        "alert": {
            "id": "ALR-10471", "rule": "Suspicious inbox rule created after a sign-in from an unfamiliar IP",
            "severity": "High", "time": "2026-12-11T03:08:12Z", "user": aisha, "host": "-",
            "summary": f"A new inbox rule was created for {aisha} minutes after a sign-in from {ATTACKER_IP} "
                       "(Frankfurt, DE). The rule moves messages and marks them as read.",
            "entities": [
                {"type": "Account", "value": aisha, "query": f'SigninLogs | where UserPrincipalName == "{aisha}" | order by TimeGenerated desc'},
                {"type": "IP", "value": ATTACKER_IP, "query": f'SigninLogs | where IPAddress == "{ATTACKER_IP}"'},
                {"type": "Inbox rule", "value": "..", "query": f'MailboxAuditLogs | where UserId == "{aisha}"'},
            ],
        },
        "comments": [],
        "sla": HIGH_SLA,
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
                       f"supplier's bank details before the morning's payment run. Sam's click was blocked. Correct "
                       f"outcome: True Positive; reset the password AND revoke sessions (a reset alone leaves the stolen "
                       f"token working), remove the rule, block the sender, warn Mei, and escalate.",
            "timeline": [
                {"time": "2026-12-10T17:31:08Z", "text": "Phishing email posing as Northgate Freight reaches three people."},
                {"time": "2026-12-10T17:46:51Z", "text": "Aisha opens the link."},
                {"time": "2026-12-10T17:47:30Z", "text": "Sign-in as Aisha from the attacker's server in Frankfurt, MFA approved by her."},
                {"time": "2026-12-10T18:02:10Z", "text": "Sam's click on the same link is blocked."},
                {"time": "2026-12-11T02:51:19Z", "text": "Attacker reuses the stolen session: no password or MFA needed."},
                {"time": "2026-12-11T02:58:40Z", "text": "Inbox rule hides mail about invoices, payments and banks."},
                {"time": "2026-12-11T03:04:12Z", "text": "Fraudulent 'updated bank details' email from Aisha's account to Mei."},
                {"time": "2026-12-11T03:08:12Z", "text": "Alert fires."}],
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
             "row_ids": ids["phish_aisha"] + ["m-09"],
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
             "how": f'SigninLogs | where UserPrincipalName == "{aisha}" and Country == "DE"'},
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
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}?! That rule came from a Frankfurt IP using a stolen session. I'm reopening it and containing now, but the attacker's had the night."},
            {"when": {"missed": "revoke_sessions"},
             "text": "Password's reset, but Aisha's sessions are still live: the attacker's token still works. I'm revoking them now, but they've had another hour in her mailbox."},
            {"when": {"missed": "remove_rule"},
             "text": "The inbox rule is still there, hiding replies about the payment. Removing it now."},
            {"when": {"missed": "reset_password"},
             "text": "Some containment steps are missing on Aisha's account. I'll finish them."},
            {"when": {"picked": "notify_users"},
             "text": "Good containment on Aisha, and thanks for warning Mei: she was about to change Northgate's bank details before the 10:00 payment run."},
            {"when": {},
             "text": "Good containment on Aisha. Did anyone warn Mei about that bank-details email? The payment run is at 10:00."},
        ],
        "carry": [
            {"when": {"correct": False}, "set": "aisha_compromise_missed",
             "note": "Aisha's compromise was closed as harmless; the attacker kept her session for the rest of the night."},
            {"when": {"correct": True, "missed": "revoke_sessions"}, "set": "aisha_token_live",
             "note": "Aisha's sessions weren't revoked: the attacker's stolen token kept working for another hour."},
            {"when": {"correct": True, "missed": "remove_rule"}, "set": "aisha_rule_live",
             "note": "The hidden inbox rule stayed on Aisha's mailbox overnight."},
            {"when": {"picked": "notify_users"}, "set": "mei_warned",
             "note": "Mei was warned about the fake bank-details email before the payment run."},
            {"when": {"not_picked": "notify_users"}, "set": "mei_not_warned",
             "note": "Nobody warned Mei about the fake bank-details email, and the payment run is at 10:00."},
        ],
    }


def incident_owen(ids):
    owen, ellie = upn("owen.pryce"), upn("ellie.ward")
    return {
        "id": "ALR-10473",
        "arrives_at": "2026-12-11T03:47:35Z",
        "title": "Mailbox access granted at night",
        "alert": {
            "id": "ALR-10473", "rule": "Mailbox permission granted outside business hours",
            "severity": "Low", "time": "2026-12-11T03:47:35Z", "user": owen, "host": "LAPTOP-OP04",
            "summary": f"{owen} granted FullAccess on the shared mailbox nightdesk@ to {ellie} at 03:47 UTC, "
                       "outside business hours (08:00-18:00).",
            "entities": [
                {"type": "Account", "value": owen, "query": f'SigninLogs | where UserPrincipalName == "{owen}" | order by TimeGenerated desc'},
                {"type": "Account", "value": ellie, "query": f'SigninLogs | where UserPrincipalName == "{ellie}" | order by TimeGenerated desc'},
                {"type": "Mailbox", "value": "nightdesk@", "query": 'MailboxAuditLogs | where Details contains "nightdesk"'},
            ],
        },
        "comments": [],
        "sla": LOW_SLA,
        "playbook": CHANGE_PLAYBOOK,
        "truth": {
            "classification": "BenignPositive",
            "summary": "Owen Pryce, the IT admin on call, gave Ellie Ward access to the night desk shared mailbox at 03:47, "
                       "from home, signed in on his own laptop with MFA. It was planned and approved as CHG-2207 for the "
                       "new night dispatch rota and happened inside its 03:30-04:30 window. The rule fired correctly on a "
                       "permission change at night, but the activity was legitimate: Benign Positive, no action.",
            "timeline": [
                {"time": "2026-12-11T03:30:00Z", "text": "CHG-2207's window opens."},
                {"time": "2026-12-11T03:41:20Z", "text": "Owen signs in from home on his own laptop, with MFA."},
                {"time": "2026-12-11T03:47:05Z", "text": "He grants Ellie FullAccess on nightdesk@. Alert fires 30 seconds later."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_change", "task": "Find the permission change behind the alert",
             "finding": "FullAccess on the nightdesk@ shared mailbox granted to Ellie Ward by Owen's account",
             "row_ids": ids["owen_grant"],
             "why": "Start from the raw change: who granted what to whom, and from where.",
             "how": f'MailboxAuditLogs | where UserId == "{owen}"'},
            {"id": "cp_who", "task": "Confirm who made the change",
             "finding": "Owen signed in at 03:41 from his usual home address on his own laptop, with MFA",
             "row_ids": ids["owen_signin"],
             "why": "His own enrolled laptop, his usual address and MFA: this is Owen at work, not someone using his account.",
             "how": f'SigninLogs | where UserPrincipalName == "{owen}" | order by TimeGenerated desc'},
            {"id": "cp_approved", "task": "Check whether the change was planned",
             "finding": "CHG-2207: an approved change to give night dispatch the nightdesk@ mailbox, 03:30-04:30 tonight",
             "row_ids": ids["chg_2207"],
             "why": "Admin work at odd hours is normal when it's planned, approved and inside its window.",
             "how": 'ChangeRequests | where Title contains "nightdesk"'},
        ],
        "decoys": [
            {"label": "Owen's earlier permission change for dispatch@", "row_ids": ids["owen_old_grant"],
             "why": "A different, older change from Tuesday afternoon."},
            {"label": "Clara Voss's newsletter rule", "row_ids": ids["clara_rule"],
             "why": "An ordinary inbox rule, unrelated to Owen's change."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "reset_password": "Locks the on-call IT admin out in the middle of an approved change.",
                "revoke_sessions": "Kicks Owen out in the middle of an approved change.",
                "disable_account": "Disables the on-call IT admin's account for planned work.",
                "isolate_host": "Cuts Owen's laptop off for an approved change.",
                "escalate": "An approved change on the calendar doesn't need the shift lead at 4 am.",
            },
        },
        "feedback": {
            "TruePositive": "Nothing suggests misuse: the admin's own laptop and home address, MFA, and an approved change inside its window.",
            "BenignPositive": "It happened, it matched the rule, and it was planned and approved.",
            "FalsePositive": "The change really happened at night, so the rule worked. Legitimate activity that matches a rule is Benign Positive.",
        },
        "lead_reactions": [
            {"when": {"picked_any": CONTAINMENT},
             "text": "You've locked Owen out halfway through an approved change, and Ellie still can't open the night desk mailbox. Check the change calendar before you contain an admin."},
            {"when": {"picked": "escalate"},
             "text": "You paged me about Owen? That change is on the calendar: CHG-2207."},
            {"when": {"correct": False},
             "text": "Owen's change was planned and approved (CHG-2207). Admin work at odd hours is normal when it's on the change calendar."},
            {"when": {}, "text": "Owen's late-night change, checked against the calendar. That's the habit."},
        ],
        "carry": [],
    }


def incident_nadia(ids):
    nadia = upn("nadia.ferreira")
    return {
        "id": "ALR-10474",
        "unless": "geo_rule_tuned",
        "arrives_at": "2026-12-11T04:31:20Z",
        "title": "Early sign-in from Iceland",
        "alert": {
            "id": "ALR-10474", "rule": "Sign-in from a country not seen for this user in 30 days",
            "severity": "Medium", "time": "2026-12-11T04:31:20Z", "user": nadia, "host": "LAPTOP-NF10",
            "summary": "Successful sign-in to Outlook from Reykjavik, Iceland (IS). This user's sign-ins in the last "
                       "30 days were all from Great Britain (GB).",
            "entities": [
                {"type": "Account", "value": nadia, "query": f'SigninLogs | where UserPrincipalName == "{nadia}" | order by TimeGenerated desc'},
                {"type": "IP", "value": NEW_OFFICE_IP, "query": f'SigninLogs | where IPAddress == "{NEW_OFFICE_IP}"'},
            ],
        },
        "comments": [],
        "sla": MEDIUM_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
        "truth": {
            "classification": "FalsePositive",
            "summary": f"Nadia Ferreira came in early to plan Friday's routes. Her first sign-in at the office since the "
                       f"office moved to its new internet line comes from {NEW_OFFICE_IP}, which the location database "
                       f"still places in Iceland. Nobody asked for the rule to be tuned after Thursday night, so it fires "
                       f"for every user on the new line. Correct outcome: False Positive, and ask for the rule to be tuned.",
            "timeline": [
                {"time": "2026-12-10T03:00:00Z", "text": "The office moves to its new internet line (CHG-2196)."},
                {"time": "2026-12-10 (daytime)", "text": "Nadia is off work."},
                {"time": "2026-12-11T04:30:55Z", "text": "Nadia signs in at the office from the new line. Alert fires."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_alert", "task": "Find the sign-in that triggered the alert",
             "finding": f"Nadia's sign-in from {NEW_OFFICE_IP} at 04:30, on her own laptop, placed in Reykjavik",
             "row_ids": ids["nadia_alert"], "why": "Start from the raw event behind the alert.",
             "how": f'SigninLogs | where UserPrincipalName == "{nadia}" and Country == "IS"'},
            {"id": "cp_scope", "task": "Check who else is using that address",
             "finding": "Dev and Ellie are on the same address tonight, from the office",
             "row_ids": ids["newip_n2"] + ids["newip_night"],
             "why": "Several people 'in Iceland' at once, all on office devices: it's the office's address.",
             "how": f'SigninLogs | where IPAddress == "{NEW_OFFICE_IP}" | order by TimeGenerated desc'},
            {"id": "cp_change", "task": "Find out why the office's address shows up abroad",
             "finding": f"The office's new internet line (CHG-2196), address {NEW_OFFICE_IP}",
             "row_ids": ids["chg_2196"] + ["m-08", "m-11"],
             "why": "The same location error as Thursday night: the rule still trusts the wrong location.",
             "how": 'ChangeRequests | where Title contains "internet"',
             "how_alt": "Or: IT's network change notice, or Priya's handover, in Mail."},
        ],
        "decoys": [
            {"label": "Tom Bryce's failed sign-ins from Amsterdam", "row_ids": ids["tom_noise"],
             "why": "Known noise (INC-5521), unrelated to Nadia."},
        ],
        "responses": {
            "required": [],
            "recommended": ["tune_rule"],
            "none_needed": True,
            "harmful": {
                "reset_password": "Nadia did nothing wrong; she's at her desk downstairs.",
                "revoke_sessions": "Signs Nadia out for a location glitch.",
                "disable_account": "Locks the planner out the morning of the Friday routes.",
                "isolate_host": "Cuts Nadia's laptop off for a location glitch.",
                "escalate": "Pages the shift lead for a known location database problem.",
            },
            "why": {
                "tune_rule": "It has fired for every user on the new office line since Thursday. Ask for it to be tuned.",
            },
        },
        "feedback": {
            "TruePositive": "Not an attack: it's the office's new internet line, the same location error as Thursday night.",
            "BenignPositive": "Nadia never signed in from Iceland: the location data is wrong, so it's a False Positive.",
            "FalsePositive": "The same broken location as Thursday night.",
        },
        "lead_reactions": [
            {"when": {"picked_any": CONTAINMENT},
             "text": "Nadia's locked out at her desk downstairs? It's the Iceland rule again. Undoing it."},
            {"when": {"correct": False},
             "text": "That's the same broken location as last night: the office line shows up as Iceland. False Positive."},
            {"when": {"picked": "tune_rule"}, "text": "The Iceland rule again, and this time it's getting tuned. Good."},
            {"when": {}, "text": "The Iceland rule fired again. It'll keep doing that until someone asks for it to be tuned."},
        ],
        "carry": [
            {"when": {"picked": "tune_rule"}, "set": "geo_rule_tuned", "clear": ["geo_rule_untuned"],
             "note": "You asked detection engineering to tune the 'new country' rule for the office's new address."},
        ],
    }


# --- Mail, queue, people -------------------------------------------------------------------

def all_mail():
    return [
        {"id": "m-01", "from": "Ravi Menon", "to": "All staff", "time": "2026-12-08T09:12:00Z",
         "subject": "Halden & Rowe at the Lisbon Logistics Expo",
         "body": "Hi all,\n\nA quick note that Lena Marsh is representing us at the Lisbon Logistics Expo this week. "
                 "She flies out on Wednesday 9 December and is back on Saturday. While she's away, Jon Hale is covering "
                 "her key accounts.\n\nGood luck, Lena!\nRavi"},
        {"id": "m-02", "from": "Security Awareness", "to": "All staff", "time": "2026-12-08T08:00:00Z",
         "subject": "Reminder: report suspicious emails",
         "body": "If an email asks you to log in, pay an invoice or open an attachment you didn't expect, use the Report "
                 "button. The SOC would rather check ten safe emails than miss one bad one."},
        {"id": "m-03", "from": "Warehouse Systems", "to": "All staff", "time": "2026-12-09T11:30:00Z",
         "subject": "Warehouse Portal maintenance, Sun 13 Dec 02:00-04:00",
         "body": "The Warehouse Portal will be unavailable during planned maintenance on Sunday 13 December between "
                 "02:00 and 04:00 UTC. Night shift: please use the paper fallback."},
        {"id": "m-04", "from": "Facilities", "to": "All staff", "time": "2026-12-09T16:00:00Z",
         "subject": "Night canteen closed this week",
         "body": "The night canteen is closed until Friday for repairs. Vending machines on floor 2 are stocked."},
        {"id": "m-05", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-09T21:40:00Z",
         "subject": "INC-5521: repeated sign-in failures for tom.bryce",
         "body": "Tom's old phone is still trying to sync mail with an expired password through his VPN app (exit node "
                 f"in Amsterdam). We've asked him to remove the account from the phone. Expect failures from "
                 f"{TOM_PHONE_IP} until he does. Ticket stays open until then."},
        {"id": "m-06", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-10T02:28:00Z",
         "subject": "Shift handover, Thu 10 Dec",
         "body": "Evening, night shift!\n\n- Quiet evening. One open alert (ALR-10442) came in just after 02:00; I didn't "
                 "get to it.\n- Known noise: Tom Bryce's old phone keeps failing sign-ins from Amsterdam. IT has it under "
                 "INC-5521; ignore it unless a sign-in succeeds.\n- Dev and Ellie are on the night warehouse shift, so "
                 "their sign-ins after midnight are normal.\n\nHave a good one,\nPriya"},
        {"id": "m-07", "from": "HR", "to": "All staff", "time": "2026-12-09T09:00:00Z",
         "subject": "December payroll date",
         "body": "December salaries will be paid on Friday 18 December because of the holidays."},
        {"id": "m-08", "from": "IT Service Desk", "to": "All staff", "time": "2026-12-09T15:10:00Z",
         "subject": "Network change tonight: new internet line for the Manchester office",
         "body": "Tonight, early on Thursday 10 December between 03:00 and 03:15 UTC, we're moving the Manchester "
                 "office to a new internet line (change CHG-2196). Expect a short drop in connectivity; you may need "
                 "to sign in again afterwards.\n\nFor the SOC: the office's public address changes from "
                 f"{OFFICE_IP} to {NEW_OFFICE_IP}.\n\nIT Service Desk"},
        {"id": "m-09", "from": "Phish Report", "to": "SOC team", "time": "2026-12-10T18:04:40Z",
         "subject": f"[User report] {PHISH_SUBJECT}",
         "body": f"Reported by: Sam Okoro\nOriginal sender: Northgate Freight Accounts <{PHISH_SENDER}>\n"
                 f"Link in message: {PHISH_URL}\n\nUser comment: \"We don't usually get invoices in HR. Looks off?\"\n\n"
                 "Status: awaiting analyst review"},
        {"id": "m-10", "if": "geo_rule_tuned", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-11T02:28:00Z",
         "subject": "Shift handover, Fri 11 Dec",
         "body": "Evening, night shift!\n\n- ALR-10469 came in just before handover, Tom Bryce's phone by the look of it. "
                 "Didn't get to it.\n- Detection engineering tuned the 'new country' rule this morning, so the office's "
                 "new internet line has stopped setting it off.\n- Finance's payment run is tomorrow at 10:00, so expect "
                 "invoice chatter.\n- Dev and Ellie are on the night warehouse shift again.\n\nHave a good one,\nPriya"},
        {"id": "m-11", "unless": "geo_rule_tuned", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-11T02:28:00Z",
         "subject": "Shift handover, Fri 11 Dec",
         "body": "Evening, night shift!\n\n- ALR-10469 came in just before handover, Tom Bryce's phone by the look of it. "
                 "Didn't get to it.\n- The day shift spent the morning closing 'new country' alerts for half the office: "
                 "the new internet line shows up as Iceland. Nobody's asked for the rule to be fixed yet, so expect "
                 "more.\n- Finance's payment run is tomorrow at 10:00, so expect invoice chatter.\n- Dev and Ellie are "
                 "on the night warehouse shift again.\n\nHave a good one,\nPriya"},
        {"id": "m-12", "if": "lena_locked_out", "from": "Ravi Menon", "to": "SOC team", "time": "2026-12-10T09:40:00Z",
         "subject": "Lena locked out during the expo",
         "body": "Hi,\n\nLena was locked out of her account for most of this morning in Lisbon, right before our pricing "
                 "presentation to two customers. I'm told it came from the SOC's night shift. Her trip was approved "
                 "weeks ago. Can someone explain what happened?\n\nRavi Menon\nOperations Manager"},
        {"id": "m-13", "if": "dev_locked_out", "from": "Dev Chauhan", "to": "SOC team", "time": "2026-12-10T05:52:00Z",
         "subject": "Kiosk lock-out",
         "body": "Whoever locked me out of the warehouse kiosk at 3 am: I was standing right next to it. The 4 am trucks "
                 "waited nearly two hours while IT sorted it out.\n\nDev"},
        {"id": "m-14", "if": "geo_rule_tuned", "from": "Detection Engineering", "to": "SOC team",
         "time": "2026-12-10T10:32:00Z", "subject": "Tuned: sign-in from a country not seen",
         "body": "Thanks to the night shift's request on ALR-10443, the 'country not seen' rule now treats "
                 f"{NEW_OFFICE_IP}, the office's new internet line, as a known location. The location database still "
                 "places that address in Iceland; we've reported it to the provider.\n\nDetection Engineering"},
        {"id": "m-15", "from": "Finance", "to": "All staff", "time": "2026-12-10T08:45:00Z",
         "subject": "Quarter-end payment run: Friday 10:00",
         "body": "The quarter-end supplier payment run is on Friday 11 December at 10:00 UTC. Please send approved "
                 "invoices to Accounts Payable by Thursday 17:00.\n\nReminder: any change to a supplier's bank details "
                 "must be confirmed by phone with the supplier before it is made.\n\nFinance"},
    ]


QUEUE = [
    {"id": "ALR-10440", "title": "Malware detected: EICAR test file", "severity": "Low", "status": "Closed",
     "owner": "Priya Shah", "created": "2026-12-09T23:52:10Z", "classification": "BenignPositive",
     "note": "IT testing the antivirus on KIOSK-WH01."},
    {"id": "ALR-10439", "title": "Multiple failed sign-ins: tom.bryce", "severity": "Low", "status": "Closed",
     "owner": "Priya Shah", "created": "2026-12-09T22:35:41Z", "classification": "BenignPositive",
     "note": "Old phone retrying an expired password. Tracked in INC-5521."},
    {"id": "ALR-10437", "title": "Mass download from SharePoint", "severity": "Medium", "status": "Closed",
     "owner": "Priya Shah", "created": "2026-12-09T19:20:03Z", "classification": "BenignPositive",
     "note": "Month-end export by Finance, confirmed with Aisha Karim."},
    {"id": "ALR-10450", "title": "Sign-in from a country not seen: mei.tanaka", "severity": "Medium", "status": "Closed",
     "owner": "Jordan Lee", "created": "2026-12-10T07:58:12Z", "classification": "FalsePositive",
     "note": "The office's new internet line shows up as Iceland. Same as ALR-10443."},
    {"id": "ALR-10457", "unless": "geo_rule_tuned", "title": "Sign-in from a country not seen: ravi.menon",
     "severity": "Medium", "status": "Closed", "owner": "Jordan Lee", "created": "2026-12-10T11:02:40Z",
     "classification": "FalsePositive", "note": "Office line geolocated to Iceland again. Closing."},
    {"id": "ALR-10458", "unless": "geo_rule_tuned", "title": "Sign-in from a country not seen: sam.okoro",
     "severity": "Medium", "status": "Closed", "owner": "Jordan Lee", "created": "2026-12-10T11:40:05Z",
     "classification": "FalsePositive", "note": "Closing in bulk. Someone should get this rule fixed."},
    {"id": "ALR-10461", "title": "Mass download from SharePoint", "severity": "Medium", "status": "Closed",
     "owner": "Jordan Lee", "created": "2026-12-10T14:12:55Z", "classification": "BenignPositive",
     "note": "Quarter-end export by Finance, confirmed with Aisha Karim."},
    {"id": "ALR-10466", "title": "Sign-in from a country not seen: aisha.karim", "severity": "Medium",
     "status": "Closed", "owner": "Priya Shah", "created": "2026-12-10T17:47:31Z",
     "classification": "BenignPositive", "note": "Frankfurt sign-in. User didn't answer; probably a VPN. Closing."},
]

COFFEE_TOPIC = {"label": "How's the coffee?",
                "text": "Terrible. Press the big button twice, it's moody. Don't drink more than three, trust me."}


def night1_people():
    return {
        "lead_intro": {
            "lines": [{"text": "Hey {name}, Morgan here, on call from home tonight. This is the first of your five nights "
                               "on the rota: get through the week in good shape and we'll talk about Tier 2. Priya's "
                               "handover is in your mail. Shout if anything High comes in."}],
            "replies": [
                {"label": "Will do.", "answer": "Cheers. Coffee machine's moody, by the way: press twice."},
                {"label": "How will I be judged?",
                 "answer": "At the end of every night I review your shift: right calls, evidence, SLAs, and whether your "
                           "response fitted the incident. A bad night is a strike. Two strikes and it's out of my hands."},
                {"label": "Anything I should know?",
                 "answer": "Tom's phone is still noisy, ignore it unless something succeeds. Otherwise: read the handover, "
                           "trust the logs, not your gut."},
            ],
        },
        "room": {"dev": {
            "greetings": [
                {"after": "ALR-10443", "text": "Still here? Busy night up there, huh."},
                {"text": "Alright? Grabbing a coffee before the 4 am trucks come in."},
            ],
            "topics": [
                {"after": "ALR-10443", "label": "Did the internet drop earlier?",
                 "text": "Yeah, around three! The kiosk went offline for ten minutes, then made me log in again. IT doing "
                         "something, I reckon."},
                {"label": "First night shift?",
                 "text": "Ha, no, I'm warehouse. Night supervisor. But you're the new SOC person, right? It's quiet until "
                         "it isn't."},
                {"label": "Seen anything odd tonight?",
                 "text": "Tom's old phone keeps buzzing at him about his email password. He's asleep, so it'll keep at it "
                         "till morning."},
                COFFEE_TOPIC,
            ],
        }},
    }


def night2_people():
    return {
        "lead_intro": {
            "lines": [
                {"text": "Night two, {name}. Finance's payment run is tomorrow morning, so expect invoice chatter, and "
                         "the queue's busier tonight. Low alerts are quick wins if you don't overthink them; just don't "
                         "let them pull you off anything High."},
                {"if": "lena_locked_out", "text": "Also: Ravi's not happy about Lena being locked out in Lisbon. "
                                                  "There's a mail from him. Let's not repeat that."},
                {"if": "dev_locked_out", "text": "And Dev's still grumbling about the kiosk."},
                {"if": "geo_rule_tuned", "text": "Good news: detection engineering tuned the Iceland rule thanks to your "
                                                 "request. The day shift owes you a coffee."},
            ],
            "replies": [
                {"label": "On it.", "answer": "Good. Priya's handover is in your mail."},
                {"label": "Any tips?",
                 "answer": "Severity first, then whatever's closest to breaching. And when an admin does something odd at "
                           "night, find out whether it was planned before you panic."},
            ],
        },
        "room": {"dev": {
            "greetings": [
                {"if": "dev_locked_out", "text": "Oh. It's you. The kiosk lock-out last night cost us two hours of "
                                                 "trucks. Just... check first, yeah?"},
                {"after": "ALR-10471", "text": "Busy again up there?"},
                {"text": "Night two! You're still here, so that's something."},
            ],
            "topics": [
                {"after": "ALR-10471", "label": "Anything about Finance?",
                 "text": "Funny you ask. Aisha was moaning yesterday that Northgate Freight sent an invoice she didn't "
                         "recognise. Something about it looking 'a bit off'. Did they change suppliers?"},
                {"after": "ALR-10473", "label": "Seen Owen tonight?",
                 "text": "Owen? Not in person, but Ellie rang him about half three: she couldn't open the night desk "
                         "mailbox for the new dispatch rota. He said he'd sort it from home."},
                {"after": "ALR-10474", "label": "Is Nadia in already?",
                 "text": "Yeah, she came in early to plan the Friday routes. She's at her desk downstairs with about "
                         "four coffees."},
                {"if": "dev_locked_out", "label": "How was last night?",
                 "text": "Two hours of trucks queuing because I couldn't log in. Ask me how I feel."},
                {"unless": "dev_locked_out", "label": "How was last night?",
                 "text": "Quiet for us. The internet blip at three, then nothing. The 4 am trucks were even on time."},
                COFFEE_TOPIC,
            ],
        }},
    }


TABLE_INFO = {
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
    "ChangeRequests": {"description": "IT's change calendar: planned changes, their owners and time windows.",
                       "columns": ["ChangeId", "Title", "Owner", "WindowStart", "WindowEnd", "Status", "Details"],
                       "summary_columns": ["ChangeId", "Title", "Owner", "WindowStart", "Status"]},
    "EmailEvents": {"description": "One row per email delivered to or sent from company mailboxes.",
                    "columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject", "DeliveryAction", "UrlCount"],
                    "summary_columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject"]},
    "UrlClickEvents": {"description": "Clicks on links in email, with the safe-links verdict.",
                       "columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"],
                       "summary_columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"]},
    "MailboxAuditLogs": {"description": "Changes to mailbox settings: rules, permissions, auto-replies.",
                         "columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"],
                         "summary_columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"]},
}


def build_night(night, prev_clock, tables, incidents, people, analyst="j.doe"):
    day = night["day"]
    clock = iso(day + timedelta(hours=2, minutes=31))
    end = iso(day + timedelta(hours=8, minutes=30))
    ch_rows, _ = change_rows(clock)
    night_tables = {}
    for name, info in TABLE_INFO.items():
        if name == "ChangeRequests":
            rows = ch_rows
        else:
            rows = [r for r in tables[name] if "TimeGenerated" not in r or r["TimeGenerated"] < end]
        night_tables[name] = dict(info, rows=rows)
    mail = []
    for m in all_mail():
        if m["time"] >= clock:
            continue
        m = dict(m)
        if prev_clock and m["time"] < prev_clock:
            m["read"] = True
        mail.append(m)
    queue = [q for q in QUEUE if q["created"] < clock and (not prev_clock or q["created"] >= prev_clock)]
    queue.sort(key=lambda q: q["created"], reverse=True)
    # Evidence must exist tonight; decoys shared between nights are trimmed to tonight's rows.
    known = {r["_id"] for t in night_tables.values() for r in t["rows"]} | {m["id"] for m in mail}
    for inc in incidents:
        for cp in inc["checkpoints"]:
            missing = [i for i in cp["row_ids"] if i not in known]
            assert not missing, f"{inc['id']}/{cp['id']}: evidence not in {night['id']}: {missing}"
        for d in inc["decoys"]:
            d["row_ids"] = [i for i in d["row_ids"] if i in known]
            assert d["row_ids"], f"{inc['id']}: decoy '{d['label']}' has no rows in {night['id']}"
    return {
        "format_version": FORMAT_VERSION,
        "id": night["id"],
        "night": night["number"],
        "date_label": night["date"],
        "title": f"Night {night['number']}: {night['title']}",
        "company": "Halden & Rowe (placeholder name)",
        "analyst": analyst,
        "shift_clock": clock,
        "shift_end": end,
        "queue": queue,
        "mail": mail,
        "tables": night_tables,
        "incidents": incidents,
        **people,
    }


def main():
    rng = random.Random(SEED)
    w = build_world(rng)
    story_lena(w)
    story_new_line(w)
    story_tom(w)
    story_aisha(w)
    story_owen(w)
    story_nadia(w)
    tables, ids = w.finish()
    _, ch_ids = change_rows("")
    ids.update(ch_ids)

    nights = [
        build_night(NIGHTS[0], None, tables, [incident_lena(ids), incident_new_line(ids)], night1_people()),
        build_night(NIGHTS[1], "2026-12-10T02:31:00Z", tables,
                    [incident_tom(ids, tables), incident_aisha(ids), incident_owen(ids), incident_nadia(ids)],
                    night2_people()),
    ]
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    for shift in nights:
        path = OUT_DIR / f"{shift['id']}.json"
        path.write_text(json.dumps(shift, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"Wrote {path.relative_to(ROOT)}", {n: len(t["rows"]) for n, t in shift["tables"].items()})

    campaign = {
        "format_version": 1,
        "title": "Night rota",
        "dates": "Thu 10 \u2013 Mon 14 December",
        "promotion": "Tier 2 analyst",
        "nights": [{"id": n["id"], "number": n["number"], "date": n["date"], "title": n["title"],
                    "teaser": n["teaser"], "shift": f"res://data/shifts/{n['id']}.json"} for n in NIGHTS]
                  + [{"id": f"night{num}", "number": num, "date": date, "title": "", "teaser": "", "shift": ""}
                     for num, date in LATER_NIGHTS],
    }
    CAMPAIGN.write_text(json.dumps(campaign, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {CAMPAIGN.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
