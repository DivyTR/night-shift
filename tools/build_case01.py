#!/usr/bin/env python3
"""Builds data/cases/case01.json: "Late-night sign-in from abroad" (Benign Positive).

Seeded, so the output is identical on every run. This is a deliberately small,
case-specific script; the general scenario generator from the design doc comes later.

All names, the company and its domain are fictional. IP addresses come from the
documentation ranges reserved by RFC 5737 (192.0.2.0/24, 198.51.100.0/24,
203.0.113.0/24), so none of them belongs to a real network.
"""
import json
import random
from datetime import datetime, timedelta, timezone
from pathlib import Path

SEED = 1001
DOMAIN = "haldenrowe.example"
OUT = Path(__file__).resolve().parent.parent / "data" / "cases" / "case01.json"

OFFICE_IP = "203.0.113.10"
APPS = ["Outlook", "Teams", "SharePoint", "Warehouse Portal"]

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


def upn(short):
    return f"{short}@{DOMAIN}"


def iso(dt):
    return dt.strftime("%Y-%m-%dT%H:%M:%SZ")


def main():
    rng = random.Random(SEED)

    # --- Devices -------------------------------------------------------------
    devices = []
    device_of = {}
    for idx, (short, _name, _role, _nights) in enumerate(STAFF):
        initials = "".join(p[0] for p in short.split(".")).upper()
        dev_name = f"LAPTOP-{initials}{idx + 1:02d}"
        dev_id = f"dvc-{rng.getrandbits(32):08x}"
        device_of[short] = (dev_name, dev_id)
        devices.append({
            "DeviceId": dev_id,
            "DeviceName": dev_name,
            "Owner": upn(short),
            "OS": rng.choice(["Windows 11 23H2", "Windows 11 24H2"]),
            "Compliant": True,
            "EnrolledOn": f"2025-{rng.randint(1, 12):02d}-{rng.randint(1, 28):02d}",
        })
    # A shared warehouse kiosk, and one non-compliant laptop as background texture.
    devices.append({"DeviceId": f"dvc-{rng.getrandbits(32):08x}", "DeviceName": "KIOSK-WH01",
                    "Owner": upn("dev.chauhan"), "OS": "Windows 11 IoT", "Compliant": True,
                    "EnrolledOn": "2024-03-02"})
    for d in devices:
        if d["Owner"] == upn("jon.hale"):
            d["Compliant"] = False  # Missed an update; unrelated to the case.

    # --- Sign-ins --------------------------------------------------------------
    signins = []

    def add_signin(dt, short, app, ip, city, country, result=0, mfa=None, device=None):
        dev_name, dev_id = device if device is not None else device_of[short]
        if mfa is None:
            mfa = "Not required (trusted office network)" if ip == OFFICE_IP else "MFA completed (Authenticator app)"
        signins.append({
            "TimeGenerated": iso(dt),
            "UserPrincipalName": upn(short),
            "AppDisplayName": app,
            "IPAddress": ip,
            "City": city,
            "Country": country,
            "DeviceName": dev_name,
            "DeviceId": dev_id,
            "ResultType": result,
            "ResultDescription": "Success" if result == 0 else "Invalid username or password",
            "MfaDetail": mfa if result == 0 else "Not reached",
        })

    home_ip = {short: f"198.51.100.{20 + i}" for i, (short, *_rest) in enumerate(STAFF)}
    day0 = datetime(2026, 12, 8, tzinfo=timezone.utc)

    for day in range(2):  # 8 and 9 December, daytime staff
        base = day0 + timedelta(days=day)
        for short, _name, _role, nights in STAFF:
            if nights:
                continue
            # Lena leaves for the airport on the 9th, so her background activity stops at noon.
            latest = 12.0 if (short == "lena.marsh" and day == 1) else 18.5
            for _ in range(rng.randint(3, 6)):
                t = base + timedelta(hours=rng.uniform(7.5, latest))
                at_office = rng.random() < 0.7
                ip = OFFICE_IP if at_office else home_ip[short]
                add_signin(t, short, rng.choice(APPS), ip, "Manchester", "GB")

    # Night staff: signing in late at night is normal for them.
    for night_start in [day0 + timedelta(hours=21), day0 + timedelta(days=1, hours=21)]:
        for short in ["dev.chauhan", "ellie.ward"]:
            for _ in range(rng.randint(3, 5)):
                t = night_start + timedelta(hours=rng.uniform(0, 5.4))
                if t > datetime(2026, 12, 10, 2, 25, tzinfo=timezone.utc):
                    continue
                add_signin(t, short, rng.choice(["Warehouse Portal", "Teams", "Outlook"]),
                           OFFICE_IP, "Manchester", "GB")

    # Lena's own story ----------------------------------------------------------
    lena_dev = device_of["lena.marsh"]

    def lena(dt, app, ip, city, country, result=0):
        add_signin(dt, "lena.marsh", app, ip, city, country, result, device=lena_dev)

    d9 = datetime(2026, 12, 9, tzinfo=timezone.utc)
    lena(d9 + timedelta(hours=13, minutes=48), "Outlook", home_ip["lena.marsh"], "Manchester", "GB")
    lena(d9 + timedelta(hours=16, minutes=2), "Teams", home_ip["lena.marsh"], "Manchester", "GB")
    d10 = datetime(2026, 12, 10, tzinfo=timezone.utc)
    lisbon_ip = "192.0.2.44"
    lena(d10 + timedelta(hours=2, minutes=12, seconds=5), "Outlook", lisbon_ip, "Lisbon", "PT", result=50126)
    lena(d10 + timedelta(hours=2, minutes=14, seconds=37), "Outlook", lisbon_ip, "Lisbon", "PT")
    lena(d10 + timedelta(hours=2, minutes=19, seconds=50), "Warehouse Portal", lisbon_ip, "Lisbon", "PT")

    # Decoy: Tom's old phone retrying an expired password through a VPN exit in NL.
    phone = ("(unregistered)", "")
    t = datetime(2026, 12, 9, 22, 3, tzinfo=timezone.utc)
    while t < datetime(2026, 12, 10, 2, 20, tzinfo=timezone.utc):
        add_signin(t, "tom.bryce", "Exchange ActiveSync", "198.51.100.200", "Amsterdam", "NL",
                   result=50126, device=phone)
        t += timedelta(minutes=30, seconds=rng.randint(-40, 40))

    signins.sort(key=lambda r: r["TimeGenerated"])
    for i, row in enumerate(signins):
        row["_id"] = f"si-{i + 1:03d}"
    # Map story rows by their (time, user) pair, which is unique for Lena.
    lena_rows = {r["TimeGenerated"]: r["_id"] for r in signins if r["UserPrincipalName"] == upn("lena.marsh")}
    story_times = {
        "last_uk_1": iso(d9 + timedelta(hours=13, minutes=48)),
        "last_uk_2": iso(d9 + timedelta(hours=16, minutes=2)),
        "typo": iso(d10 + timedelta(hours=2, minutes=12, seconds=5)),
        "alert": iso(d10 + timedelta(hours=2, minutes=14, seconds=37)),
        "portal": iso(d10 + timedelta(hours=2, minutes=19, seconds=50)),
    }
    story_ids = {k: lena_rows[v] for k, v in story_times.items()}

    for i, d in enumerate(devices):
        d["_id"] = f"dv-{i + 1:03d}"
    lena_device_row = next(d["_id"] for d in devices if d["DeviceName"] == lena_dev[0])

    # --- Travel requests ---------------------------------------------------------
    travel = [
        {"RequestId": "TR-2291", "Employee": upn("ravi.menon"), "Destination": "Rotterdam, NL",
         "DepartDate": "2026-11-17", "ReturnDate": "2026-11-19", "Status": "Completed", "ApprovedBy": upn("mei.tanaka")},
        {"RequestId": "TR-2304", "Employee": upn("lena.marsh"), "Destination": "Lisbon, PT",
         "DepartDate": "2026-12-09", "ReturnDate": "2026-12-12", "Status": "Approved", "ApprovedBy": upn("ravi.menon")},
        {"RequestId": "TR-2307", "Employee": upn("jon.hale"), "Destination": "Dublin, IE",
         "DepartDate": "2026-12-15", "ReturnDate": "2026-12-16", "Status": "Pending", "ApprovedBy": ""},
        {"RequestId": "TR-2310", "Employee": upn("nadia.ferreira"), "Destination": "Porto, PT",
         "DepartDate": "2027-01-11", "ReturnDate": "2027-01-14", "Status": "Approved", "ApprovedBy": upn("ravi.menon")},
    ]
    for i, tr in enumerate(travel):
        tr["_id"] = f"tr-{i + 1:03d}"
    lena_travel_row = "tr-002"

    lena_gb_rows = [r["_id"] for r in signins
                    if r["UserPrincipalName"] == upn("lena.marsh") and r["Country"] == "GB"]
    tom_failures = [r["_id"] for r in signins if r["UserPrincipalName"] == upn("tom.bryce") and r["ResultType"] != 0]
    jon_device_row = next(d["_id"] for d in devices if d["Owner"] == upn("jon.hale"))
    lena_upn = upn("lena.marsh")

    case = {
        "format_version": 3,
        "id": "case01",
        "title": "Late-night sign-in from abroad",
        "company": "Halden & Rowe (placeholder name)",
        "shift_clock": "2026-12-10T02:31:00Z",
        "analyst": "j.doe",
        "alert": {
            "id": "ALR-10442",
            "rule": "Sign-in from a country not seen for this user in 30 days",
            "severity": "Medium",
            "time": story_times["alert"],
            "user": lena_upn,
            "host": lena_dev[0],
            "summary": "Successful sign-in to Outlook from Lisbon, Portugal (PT). "
                       "This user's sign-ins in the last 30 days were all from Great Britain (GB).",
            "entities": [
                {"type": "Account", "value": lena_upn,
                 "query": "SigninLogs | where UserPrincipalName == \"%s\" | order by TimeGenerated desc" % lena_upn},
                {"type": "Host", "value": lena_dev[0],
                 "query": "Devices | where DeviceName == \"%s\"" % lena_dev[0]},
                {"type": "IP", "value": lisbon_ip,
                 "query": "SigninLogs | where IPAddress == \"%s\"" % lisbon_ip},
            ],
        },
        # Incidents already handled earlier tonight; shown in the queue for context only.
        "queue": [
            {"id": "ALR-10440", "title": "Malware detected: EICAR test file", "severity": "Low",
             "status": "Closed", "owner": "Priya Shah", "created": "2026-12-09T23:52:10Z",
             "classification": "BenignPositive", "note": "IT testing the antivirus on KIOSK-WH01."},
            {"id": "ALR-10439", "title": "Multiple failed sign-ins: tom.bryce", "severity": "Low",
             "status": "Closed", "owner": "Priya Shah", "created": "2026-12-09T22:35:41Z",
             "classification": "BenignPositive", "note": "Old phone retrying an expired password. Tracked in INC-5521."},
            {"id": "ALR-10437", "title": "Mass download from SharePoint", "severity": "Medium",
             "status": "Closed", "owner": "Priya Shah", "created": "2026-12-09T19:20:03Z",
             "classification": "BenignPositive", "note": "Quarter-end export by Finance, confirmed with Aisha Karim."},
        ],
        "comments": [
            {"author": "Priya Shah (evening shift)", "time": "2026-12-10T02:28:00Z",
             "text": "Came in just after 02:00 and I didn't get to it before handover. My handover notes are in your mail."},
        ],
        # The analyst's inbox. Context lives here, mixed with ordinary company mail.
        "mail": [
            {"id": "m-01", "from": "Ravi Menon", "to": "All staff", "time": "2026-12-08T09:12:00Z",
             "subject": "Halden & Rowe at the Lisbon Logistics Expo",
             "body": "Hi all,\n\nA quick note that Lena Marsh is representing us at the Lisbon Logistics Expo "
                     "this week. She flies out on Tuesday 9 December and is back on Friday. While she's away, "
                     "Jon Hale is covering her key accounts.\n\nGood luck, Lena!\nRavi"},
            {"id": "m-02", "from": "Security Awareness", "to": "All staff", "time": "2026-12-08T08:00:00Z",
             "subject": "Reminder: report suspicious emails",
             "body": "If an email asks you to log in, pay an invoice or open an attachment you didn't expect, "
                     "use the Report button. The SOC would rather check ten safe emails than miss one bad one."},
            {"id": "m-03", "from": "Warehouse Systems", "to": "All staff", "time": "2026-12-09T11:30:00Z",
             "subject": "Warehouse Portal maintenance, Sat 13 Dec 02:00-04:00",
             "body": "The Warehouse Portal will be unavailable during planned maintenance on Saturday "
                     "13 December between 02:00 and 04:00 UTC. Night shift: please use the paper fallback."},
            {"id": "m-04", "from": "Facilities", "to": "All staff", "time": "2026-12-09T16:00:00Z",
             "subject": "Night canteen closed this week",
             "body": "The night canteen is closed until Friday for repairs. Vending machines on floor 2 are stocked."},
            {"id": "m-05", "from": "IT Service Desk", "to": "SOC team", "time": "2026-12-09T21:40:00Z",
             "subject": "INC-5521: repeated sign-in failures for tom.bryce",
             "body": "Tom's old phone is still trying to sync mail with an expired password through his VPN "
                     "app (exit node in Amsterdam). We've asked him to remove the account from the phone. "
                     "Expect failures from 198.51.100.200 until he does. Ticket stays open until then."},
            {"id": "m-06", "from": "Priya Shah", "to": "SOC team", "time": "2026-12-10T02:28:00Z",
             "subject": "Shift handover, 10 Dec",
             "body": "Evening, night shift!\n\n"
                     "- Quiet evening. One open alert (ALR-10442) came in just after 02:00; I didn't get to it.\n"
                     "- Known noise: Tom Bryce's old phone keeps failing sign-ins from Amsterdam. IT has it "
                     "under INC-5521; ignore it unless a sign-in succeeds.\n"
                     "- Dev and Ellie are on the night warehouse shift, so their sign-ins after midnight are normal.\n\n"
                     "Have a good one,\nPriya"},
        ],
        # Response-time targets for this severity. The clock starts when the alert is created.
        "sla": {"name": "Medium severity", "acknowledge_minutes": 30, "resolve_minutes": 120},
        # Generic triage steps for this alert type (Standard mode). They teach the method,
        # not the answer; the player can tick them as personal notes, and they are not scored.
        "playbook": {
            "name": "Suspicious sign-in triage",
            "steps": [
                {"id": "pb1", "text": "Find the raw sign-in event behind the alert."},
                {"id": "pb2", "text": "Compare it with the user's normal sign-in pattern."},
                {"id": "pb3", "text": "Check whether the device is known and trusted."},
                {"id": "pb4", "text": "Look for a legitimate reason for the activity."},
                {"id": "pb5", "text": "Look for signs of password guessing or attacker follow-up."},
            ],
        },
        "tables": {
            "SigninLogs": {
                "description": "One row per sign-in attempt to company apps.",
                "columns": ["TimeGenerated", "UserPrincipalName", "AppDisplayName", "IPAddress", "City",
                            "Country", "DeviceName", "DeviceId", "ResultType", "ResultDescription", "MfaDetail"],
                "rows": signins,
                "summary_columns": ["TimeGenerated", "UserPrincipalName", "City", "Country", "DeviceName", "ResultDescription"],
            },
            "Devices": {
                "description": "Company-managed devices and their compliance state.",
                "columns": ["DeviceId", "DeviceName", "Owner", "OS", "Compliant", "EnrolledOn"],
                "rows": devices,
                "summary_columns": ["DeviceName", "Owner", "Compliant", "OS"],
            },
            "TravelRequests": {
                "description": "Business travel requests from the HR system.",
                "columns": ["RequestId", "Employee", "Destination", "DepartDate", "ReturnDate", "Status", "ApprovedBy"],
                "rows": travel,
                "summary_columns": ["RequestId", "Employee", "Destination", "DepartDate", "ReturnDate", "Status"],
            },
        },
        "truth": {
            "classification": "BenignPositive",
            "summary": (
                "Lena Marsh flew to Lisbon on 9 December for a trip her manager approved (TR-2304). "
                "At 02:12 she mistyped her password once, then signed in at 02:14 from her own "
                "company laptop and completed MFA. The rule fired correctly, because Portugal really "
                "was a new country for her, but the activity was legitimate. Correct outcome: close "
                "as Benign Positive, no containment."
            ),
            "timeline": [
                {"time": story_times["last_uk_2"], "text": "Last sign-in from Manchester, on her own laptop."},
                {"time": "2026-12-09 (evening)", "text": "Flies to Lisbon; travel approved in TR-2304."},
                {"time": story_times["typo"], "text": "One failed sign-in from Lisbon: wrong password."},
                {"time": story_times["alert"], "text": "Successful sign-in with MFA from the same laptop. Alert fires."},
                {"time": story_times["portal"], "text": "Opens the Warehouse Portal from the same laptop."},
            ],
        },
        # Investigation tasks. "task" is shown while playing; "finding" and "why" only in the debrief.
        # A task is done when the player pins any row listed in row_ids. "how" is a query that finds one.
        "checkpoints": [
            {"id": "cp_alert", "task": "Find the sign-in that triggered the alert",
             "finding": "The alerting sign-in: Outlook from Lisbon on LAPTOP-LM01, MFA completed",
             "row_ids": [story_ids["alert"]],
             "why": "Always start from the raw event behind the alert, not the alert's summary.",
             "how": "SigninLogs | where UserPrincipalName == \"%s\" and Country == \"PT\"" % lena_upn},
            {"id": "cp_history", "task": "Review the user's sign-in history before the alert",
             "finding": "Her earlier sign-ins were from Manchester on the same laptop",
             "row_ids": lena_gb_rows,
             "why": "Last UK sign-in at 16:02, roughly ten hours before the alert: enough time for a "
                    "flight, so there is no impossible travel.",
             "how": "SigninLogs | where UserPrincipalName == \"%s\" | order by TimeGenerated desc" % lena_upn},
            {"id": "cp_failed", "task": "Explain the failed sign-in just before the alert",
             "finding": "The failed attempt at 02:12 was a single wrong password",
             "row_ids": [story_ids["typo"]],
             "why": "One failure followed by a success on the same device looks like a typo, "
                    "not password guessing, which shows many failures.",
             "how": "SigninLogs | where UserPrincipalName == \"%s\" and ResultType != 0" % lena_upn},
            {"id": "cp_device", "task": "Verify the device used for the sign-in",
             "finding": "The Lisbon sign-in came from Lena's own registered, compliant laptop",
             "row_ids": [lena_device_row],
             "why": "Same DeviceId as her enrolled laptop in the Devices table. A stolen password alone "
                    "does not give an attacker her managed device.",
             "how": "Devices | where DeviceName == \"%s\"" % lena_dev[0]},
            {"id": "cp_reason", "task": "Look for a business reason for the location",
             "finding": "Lena has approved travel to Lisbon for these dates",
             "row_ids": [lena_travel_row, "m-01"],
             "why": "TR-2304 places her in Lisbon from 9 to 12 December, approved by her manager, and "
                    "an all-staff email announced the trip.",
             "how": "TravelRequests | where Employee contains \"lena\"",
             "how_alt": "Or: the all-staff email from Ravi Menon about the Lisbon Logistics Expo, in Mail."},
        ],
        # Rows that look interesting but are unrelated. Pinning them costs points.
        "decoys": [
            {"label": "Tom Bryce's failed sign-ins from Amsterdam", "row_ids": tom_failures,
             "why": "Known noise from the handover (INC-5521), unrelated to Lena's alert."},
            {"label": "Jon Hale's non-compliant laptop", "row_ids": [jon_device_row],
             "why": "A real hygiene issue, but nothing to do with this alert."},
            {"label": "The IT ticket about Tom's phone (INC-5521)", "row_ids": ["m-05"],
             "why": "Explains known noise for a different user; not evidence about Lena."},
        ],
        "feedback": {
            "TruePositive": "Nothing here points to compromise: own managed laptop, approved travel, MFA "
                            "completed, and a believable gap since the last UK sign-in. Escalating would "
                            "wake the shift lead and could lock a travelling colleague out.",
            "BenignPositive": "The activity really happened and the rule matched it, but it was "
                              "legitimate business travel.",
            "FalsePositive": "False Positive is for when the rule fires on activity that did not happen "
                             "or does not match the rule. Here the sign-in really came from a new country, "
                             "so the rule worked; the activity was simply legitimate: Benign Positive.",
        },
    }

    OUT.parent.mkdir(parents=True, exist_ok=True)
    OUT.write_text(json.dumps(case, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
    counts = {name: len(t["rows"]) for name, t in case["tables"].items()}
    print(f"Wrote {OUT} {counts}")


if __name__ == "__main__":
    main()
