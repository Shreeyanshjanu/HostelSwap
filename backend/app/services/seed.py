"""Seed reference data: hostels + curated hostel-policy library.

Every article paraphrases a specific document; `is_official` is true only for
documents hosted on lpu.in. Run: python -m app.services.seed
"""
from __future__ import annotations

from datetime import datetime, timezone

from app.core.firebase import db
from app.services.swaps import seed_hostels

PART_C = ("Prospectus 2026 – Guidelines and Application Forms (Part C)",
          "https://www.lpu.in/lpu-assets/download/prospectus/guidelines-and-application-forms-part-c.pdf")
COND = ("Conditions of availing Residential facility",
        "https://www.lpu.in/lpu-assets/download/conditions-for-availing-residential-facility.pdf")
RES = ("LPU Hostels & Residences (Residential Services page)", "https://www.lpu.in/student-services/residence.php")
GUIDE = ("Students Residential, Mess, Laundry, Transport, Parking & Loan Facility Guidelines",
         "https://www.lpu.in/lpu-assets/download/Students-Residential-Mess-Laundry-Transport-Parking-Loan-Facility.pdf")
REFUND = ("Refund Policy for Indian Applicants (2026)", "https://www.lpu.in/downloads/refund-policy-general.pdf")
BLOG = ("Perks of being a hosteller at LPU (LPU Happenings blog)", "https://happenings.lpu.in/perks-of-being-a-hosteller-at-lpu/")
SAFE = ("How LPU is providing the safest environment (LPU Happenings blog)", "https://happenings.lpu.in/lpu-providing-safest-environment/")
HANDBOOK = ("Hostel Residents Handbook (student version) – third-party copy",
            "https://www.studocu.com/in/document/lovely-professional-university/computer-networks/hostel-residents-handbook-2024-25-student-guide-lpu/132162456")

ARTICLES = [
    ("room change", "First hostel/room change is free, then ₹1,000 each",
     "A student may change the allotted hostel/room (subject to availability) without processing charges the first time in a session. "
     "Each later shifting is processed with a ₹1,000 processing charge. For freshers, the first instance is counted after reporting to the hostel.",
     PART_C, 18, True),
    ("room change", "Downgrading is only allowed before reporting",
     "Changing to a lower-charge room category (downgrade) is permissible only before reporting to the hostel, with the same processing charges as other changes.",
     PART_C, 18, True),
    ("room change", "How to request a change in UMS",
     "The student handbook describes the path UMS → Residential Services → Residential Facilities Booking → Hostel Booking for changing a hostel seat. "
     "Upgrades require paying the difference between room categories. Verify the current process in UMS.",
     HANDBOOK, 4, False),
    ("occupancy", "Rooms below full occupancy can be consolidated",
     "If roommates leave and a room is under-occupied, the university may shift remaining students to another room of the same pattern (not necessarily the same block). "
     "Students who want to keep the room may be charged rent for the actual occupancy, e.g. 3-seater fee for three students in a 4-seater.",
     COND, None, True),
    ("joining", "Report within 3 days or the room may be de-allocated",
     "If a student does not report within 3 days after the scheduled start of session, the allotted residential facility may be de-allocated. "
     "A later allotment may not be of the same category or pattern.",
     COND, None, True),
    ("discipline", "Absence without permission can lead to disciplinary action",
     "Being absent from the residential facility without permission, or violating university guidelines, can lead to disciplinary action up to withdrawal of the residential facility.",
     GUIDE, None, True),
    ("allowed items", "Electrical items you may keep",
     "Residents may keep electric kettles, irons, steamers, shaving sets, trimmers, hair straighteners and hair dryers. Extra electricity used by these items is billed to the student.",
     RES, None, True),
    ("mess", "Mess serves vegetarian meals",
     "The residential page lists the mess facility as serving vegetarian meals only.", RES, None, True),
    ("refund", "Leaving mid-session usually means no refund",
     "A student who leaves or withdraws from the residential facility during the session has no claim to a refund after the last refund date in the Refund Policy, "
     "and may remain liable for charges for the remaining period.", COND, None, True),
    ("refund", "Refund requests and deadlines",
     "Refund requests for residential and other charges are accepted only until the dates in the current Refund Policy and must follow the prescribed application process.",
     REFUND, None, True),
    ("timings", "Girls' hostel entry time",
     "LPU's blog states girls must be inside their hostels by about 6 PM in winter and 7–7:30 PM in summer; late arrivals may lead to wardens calling parents. Confirm current timings with your warden.",
     SAFE, None, False),
    ("leave", "Leave types for hostellers",
     "LPU's blog describes Day leave, Day-extended leave and Night leave. Girls apply for leave to leave campus even during the day. Check UMS for the current rules.",
     BLOG, None, False),
]


def seed_policies() -> int:
    col = db().collection("hostel_policies")
    for d in col.stream():
        d.reference.delete()
    b = db().batch()
    for i, (topic, title, summary, (st, url), page, official) in enumerate(ARTICLES):
        b.set(col.document(f"p{i:02d}"), {"id": f"p{i:02d}", "topic": topic, "title": title, "summary": summary,
                                         "source_title": st, "source_url": url, "page": page, "is_official": official,
                                         "updated_at": datetime.now(timezone.utc)})
    b.commit()
    return len(ARTICLES)


if __name__ == "__main__":
    seed_hostels()
    print("hostels seeded; policies:", seed_policies())
