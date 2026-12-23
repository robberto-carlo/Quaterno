package dev.carlo.quaterno

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

private const val CLASS_MARGIN_MINUTES = 15

internal data class ClassSlot(
    val name: String,
    val day: Int,
    val start: Int,
    val end: Int,
    val from: LocalDate?,
    val to: LocalDate?
)

internal class ClassSchedule(raw: List<Map<String, Any?>>, private val zone: ZoneId = ZoneId.systemDefault()) {
    private val slots = raw.map { slot ->
        ClassSlot(
            slot.getValue("name") as String,
            (slot.getValue("day") as Number).toInt(),
            (slot.getValue("start") as Number).toInt(),
            (slot.getValue("end") as Number).toInt(),
            (slot["fromDate"] as? String)?.let(LocalDate::parse),
            (slot["toDate"] as? String)?.let(LocalDate::parse)
        )
    }.groupBy { it.day }

    // Null excludes automatic photos; an empty name means conflicting classes.
    fun subject(time: Long): String? {
        if (time <= 0) return null
        val local = Instant.ofEpochMilli(time).atZone(zone)
        val date = local.toLocalDate()
        val seconds = local.toLocalTime().toSecondOfDay()
        val matches = slots[date.dayOfWeek.value].orEmpty().filter {
            (it.from == null || !date.isBefore(it.from)) &&
                (it.to == null || !date.isAfter(it.to)) &&
                seconds >= (it.start - CLASS_MARGIN_MINUTES) * 60 &&
                seconds <= (it.end + CLASS_MARGIN_MINUTES) * 60
        }
        if (matches.isEmpty()) return null
        val exact = matches.filter { seconds >= it.start * 60 && seconds < it.end * 60 }
        val names = (exact.ifEmpty { matches }).map { it.name }.distinct()
        return names.singleOrNull().orEmpty()
    }
}
