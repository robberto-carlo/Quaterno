package dev.carlo.quaterno

import java.time.LocalDateTime
import java.time.ZoneId

fun main() {
    val zone = ZoneId.of("America/Monterrey")
    fun slot(name: String, start: Int, end: Int, day: Int = 1,
             from: String? = "2026-08-10", to: String? = "2026-08-31") =
        mapOf("name" to name, "day" to day, "start" to start, "end" to end,
              "fromDate" to from, "toDate" to to)
    val a = slot("A", 480, 540)
    val b = slot("B", 550, 600)
    val schedule = ClassSchedule(listOf(a, b), zone)
    fun time(value: String) = LocalDateTime.parse(value).atZone(zone).toInstant().toEpochMilli()
    val cases = mapOf(
        "2026-08-10T07:44:59" to null,
        "2026-08-10T07:45:00" to "A",
        "2026-08-10T08:00:00" to "A",
        "2026-08-10T08:58:00" to "A",
        "2026-08-10T09:05:00" to "",
        "2026-08-10T09:10:00" to "B",
        "2026-08-10T10:15:00" to "B",
        "2026-08-10T10:15:01" to null,
        "2026-08-11T08:30:00" to null,
        "2026-08-03T08:30:00" to null,
        "2026-08-31T08:30:00" to "A",
        "2026-09-07T08:30:00" to null
    )
    for ((stamp, expected) in cases) {
        check(schedule.subject(time(stamp)) == expected) { "Failed $stamp" }
    }
    check(schedule.subject(0) == null)
    check(ClassSchedule(emptyList(), zone).subject(time("2026-08-10T08:30:00")) == null)
    val permanent = ClassSchedule(listOf(slot("C", 480, 540, 2, null, null)), zone)
    check(permanent.subject(time("2027-01-05T08:30:00")) == "C")
    val repeated = ClassSchedule(listOf(a, a), zone)
    check(repeated.subject(time("2026-08-10T08:30:00")) == "A")
    // 8,000 photo timestamps outside class never reach the classifier.
    check((0 until 8000).count { schedule.subject(time("2026-08-10T04:00:00") + it) != null } == 0)
    println("17 schedule checks passed")
}
