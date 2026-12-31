#include "backend.h"

#include <QDBusConnection>
#include <QDBusInterface>
#include <QDBusMessage>
#include <QDBusObjectPath>
#include <QDBusReply>
#include <QDateTime>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QLocale>
#include <QRegularExpression>
#include <QSaveFile>
#include <QStandardPaths>
#include <QTime>
#include <QTimeZone>
#include <QTimer>
#include <QUrl>
#include <QUuid>
#include <algorithm>

namespace {

QString defaultDataFilePath() {
    return QDir::homePath() + "/.local/state/wacos-apps/calendar.json";
}

QString unescapeIcs(QString s) {
    s.replace("\\\\", QString(QChar('\x01')));
    s.replace("\\n", "\n");
    s.replace("\\N", "\n");
    s.replace("\\,", ",");
    s.replace("\\;", ";");
    s.replace(QString(QChar('\x01')), "\\");
    return s;
}

QString escapeIcs(QString s) {
    s.replace("\\", "\\\\");
    s.replace("\r\n", "\n");
    s.replace("\r", "\n");
    s.replace("\n", "\\n");
    s.replace(",", "\\,");
    s.replace(";", "\\;");
    return s;
}

bool parseIcsDateTime(const QString &value, bool isDateOnly, QDate *outDate, QString *outTime) {
    const QString v = value.trimmed();
    if (isDateOnly || v.size() == 8) {
        const QDate d = QDate::fromString(v.left(8), "yyyyMMdd");
        if (!d.isValid())
            return false;
        *outDate = d;
        *outTime = "00:00";
        return true;
    }
    if (v.size() >= 15 && v[8] == 'T') {
        const QString clean = v.left(15);
        QDateTime dt = QDateTime::fromString(clean, "yyyyMMdd'T'HHmmss");
        if (!dt.isValid())
            return false;
        if (v.endsWith('Z')) {
            dt.setTimeZone(QTimeZone::utc());
            dt = dt.toLocalTime();
        }
        *outDate = dt.date();
        *outTime = dt.time().toString("HH:mm");
        return true;
    }
    return false;
}

QString newId(const QString &prefix) {
    return prefix + "-" + QUuid::createUuid().toString(QUuid::WithoutBraces).left(12);
}

bool isValidHexColor(const QString &c) {
    static const QRegularExpression re("^#[0-9a-fA-F]{6}$");
    return re.match(c).hasMatch();
}

} // namespace

Backend::Backend(const QString &dataFilePath, const QDate &initialToday, QObject *parent)
    : QObject(parent),
      m_dataPath(dataFilePath.isEmpty() ? defaultDataFilePath() : dataFilePath),
      m_today(initialToday.isValid() ? initialToday : QDate::currentDate()),
      m_selectedDate(m_today),
      m_miniMonth(m_today.year(), m_today.month(), 1) {
    if (!loadFromDisk()) {
        seedDefaults();
        saveToDisk();
    }

    // Only keep a gentle clock tick to advance the "now" red line once per minute
    // when no explicit test date was injected.
    if (!initialToday.isValid()) {
        auto *clock = new QTimer(this);
        clock->setInterval(60000);
        connect(clock, &QTimer::timeout, this, &Backend::timeTicked);
        clock->start();
    }
}

QStringList Backend::calendarPalette() const {
    return {"#0A84FF", "#FF453A", "#FF9F0A", "#30D158", "#BF5AF2", "#FFD60A", "#64D2FF", "#AC8E68"};
}

QString Backend::defaultExportPath() const {
    QString base = QStandardPaths::writableLocation(QStandardPaths::DocumentsLocation);
    if (base.isEmpty())
        base = QDir::homePath();
    return base + "/calendar-export.ics";
}

void Backend::setViewMode(int mode) {
    const int clamped = std::clamp(mode, 0, 2);
    if (m_viewMode == clamped)
        return;
    m_viewMode = clamped;
    emit viewChanged();
    emit modelChanged();
}

QString Backend::headerTitle() const {
    const QLocale loc;
    if (m_viewMode == 0)
        return loc.toString(m_selectedDate, QStringLiteral("ddd, MMM d, yyyy"));
    if (m_viewMode == 1) {
        const QDate start = startOfWeek(m_selectedDate);
        const QDate end = start.addDays(6);
        if (start.month() == end.month())
            return loc.toString(start, QStringLiteral("MMMM yyyy"));
        if (start.year() == end.year())
            return loc.toString(start, QStringLiteral("MMM")) + " – "
                   + loc.toString(end, QStringLiteral("MMM yyyy"));
        return loc.toString(start, QStringLiteral("MMM yyyy")) + " – "
               + loc.toString(end, QStringLiteral("MMM yyyy"));
    }
    return loc.toString(m_selectedDate, QStringLiteral("MMMM yyyy"));
}

QString Backend::miniMonthTitle() const {
    return QLocale().toString(m_miniMonth, QStringLiteral("MMMM yyyy"));
}

void Backend::setSearchQuery(const QString &query) {
    if (m_searchQuery == query)
        return;
    m_searchQuery = query;
    emit searchChanged();
    emit modelChanged();
}

int Backend::currentMinuteOfDay() const {
    const QTime now = QTime::currentTime();
    return now.hour() * 60 + now.minute();
}

QVariantList Backend::hours() const {
    QVariantList out;
    for (int h = 0; h < 24; ++h) {
        QVariantMap row;
        row.insert("hour", h);
        row.insert("label", QTime(h, 0).toString("HH:mm"));
        out.append(row);
    }
    return out;
}

QDate Backend::startOfWeek(const QDate &d) const {
    // Sunday-start layout matching macOS Calendar default.
    const int offset = d.dayOfWeek() % 7;
    return d.addDays(-offset);
}

int Backend::parseMinutes(const QString &hhmm, int fallback) const {
    const QTime t = QTime::fromString(hhmm, "HH:mm");
    if (!t.isValid())
        return fallback;
    return t.hour() * 60 + t.minute();
}

QString Backend::calendarColor(const QString &calendarId) const {
    for (const auto &c : m_calendars)
        if (c.id == calendarId)
            return c.color;
    return "#0A84FF";
}

QString Backend::calendarName(const QString &calendarId) const {
    for (const auto &c : m_calendars)
        if (c.id == calendarId)
            return c.name;
    return tr("Personal");
}

bool Backend::isCalendarVisible(const QString &calendarId) const {
    for (const auto &c : m_calendars)
        if (c.id == calendarId)
            return c.visible;
    return true;
}

QVariantMap Backend::toVariantMap(const EventItem &ev) const {
    QVariantMap m;
    m.insert("id", ev.id);
    m.insert("calendarId", ev.calendarId);
    m.insert("calendarName", calendarName(ev.calendarId));
    m.insert("color", calendarColor(ev.calendarId));
    m.insert("title", ev.title);
    m.insert("date", ev.date.toString(Qt::ISODate));
    m.insert("displayDate", QLocale().toString(ev.date, QLocale::ShortFormat));
    m.insert("startTime", ev.startTime);
    m.insert("endTime", ev.endTime);
    m.insert("allDay", ev.allDay);
    m.insert("location", ev.location);
    m.insert("notes", ev.notes);
    const int startMin = parseMinutes(ev.startTime, 9 * 60);
    const int endMin = std::max(startMin + 30, parseMinutes(ev.endTime, startMin + 60));
    m.insert("startMinute", startMin);
    m.insert("durationMinutes", std::max(30, endMin - startMin));
    m.insert("timeLabel", ev.allDay ? tr("All Day") : (ev.startTime + " – " + ev.endTime));
    return m;
}

QVariantList Backend::calendars() const {
    QVariantList out;
    for (const auto &c : m_calendars) {
        QVariantMap m;
        m.insert("id", c.id);
        m.insert("name", c.name);
        m.insert("color", c.color);
        m.insert("visible", c.visible);
        out.append(m);
    }
    return out;
}

QVariantList Backend::miniMonthDays() const {
    QVariantList out;
    const QDate first(m_miniMonth.year(), m_miniMonth.month(), 1);
    QDate cursor = startOfWeek(first);
    for (int i = 0; i < 42; ++i) {
        bool hasEvent = false;
        for (const auto &ev : m_events) {
            if (ev.date == cursor && isCalendarVisible(ev.calendarId)) {
                hasEvent = true;
                break;
            }
        }
        QVariantMap d;
        d.insert("date", cursor.toString(Qt::ISODate));
        d.insert("day", cursor.day());
        d.insert("inMonth", cursor.month() == m_miniMonth.month());
        d.insert("isToday", cursor == m_today);
        d.insert("isSelected", cursor == m_selectedDate);
        d.insert("hasEvent", hasEvent);
        out.append(d);
        cursor = cursor.addDays(1);
    }
    return out;
}

QVariantList Backend::monthGridDays() const {
    QVariantList out;
    const QDate first(m_selectedDate.year(), m_selectedDate.month(), 1);
    QDate cursor = startOfWeek(first);
    for (int i = 0; i < 42; ++i) {
        QList<EventItem> dayEvs;
        for (const auto &ev : m_events) {
            if (ev.date == cursor && isCalendarVisible(ev.calendarId))
                dayEvs.append(ev);
        }
        std::sort(dayEvs.begin(), dayEvs.end(), [this](const EventItem &a, const EventItem &b) {
            if (a.allDay != b.allDay)
                return a.allDay;
            return parseMinutes(a.startTime, 0) < parseMinutes(b.startTime, 0);
        });
        QVariantList evList;
        for (const auto &ev : dayEvs)
            evList.append(toVariantMap(ev));

        QVariantMap d;
        d.insert("date", cursor.toString(Qt::ISODate));
        d.insert("day", cursor.day());
        d.insert("monthShort", QLocale().toString(cursor, QStringLiteral("MMM")));
        d.insert("inMonth", cursor.month() == m_selectedDate.month());
        d.insert("isToday", cursor == m_today);
        d.insert("isSelected", cursor == m_selectedDate);
        d.insert("events", evList);
        d.insert("overflowCount", std::max(0, static_cast<int>(dayEvs.size()) - 3));
        out.append(d);
        cursor = cursor.addDays(1);
    }
    return out;
}

QVariantList Backend::weekDays() const {
    QVariantList out;
    const QDate start = startOfWeek(m_selectedDate);
    const QLocale loc;
    for (int i = 0; i < 7; ++i) {
        const QDate cur = start.addDays(i);
        QVariantList timed;
        QVariantList allDay;
        for (const auto &ev : m_events) {
            if (ev.date == cur && isCalendarVisible(ev.calendarId)) {
                if (ev.allDay)
                    allDay.append(toVariantMap(ev));
                else
                    timed.append(toVariantMap(ev));
            }
        }
        std::sort(timed.begin(), timed.end(), [](const QVariant &a, const QVariant &b) {
            return a.toMap().value("startMinute").toInt() < b.toMap().value("startMinute").toInt();
        });
        QVariantMap d;
        d.insert("date", cur.toString(Qt::ISODate));
        d.insert("dayNumber", cur.day());
        d.insert("dayShort", loc.toString(cur, QStringLiteral("ddd")).toUpper());
        d.insert("isToday", cur == m_today);
        d.insert("isSelected", cur == m_selectedDate);
        d.insert("events", timed);
        d.insert("allDayEvents", allDay);
        out.append(d);
    }
    return out;
}

QVariantList Backend::dayEvents() const {
    QList<EventItem> list;
    for (const auto &ev : m_events) {
        if (ev.date == m_selectedDate && !ev.allDay && isCalendarVisible(ev.calendarId))
            list.append(ev);
    }
    std::sort(list.begin(), list.end(), [this](const EventItem &a, const EventItem &b) {
        return parseMinutes(a.startTime, 0) < parseMinutes(b.startTime, 0);
    });
    QVariantList out;
    for (const auto &ev : list)
        out.append(toVariantMap(ev));
    return out;
}

QVariantList Backend::dayAllDayEvents() const {
    QVariantList out;
    for (const auto &ev : m_events) {
        if (ev.date == m_selectedDate && ev.allDay && isCalendarVisible(ev.calendarId))
            out.append(toVariantMap(ev));
    }
    return out;
}

QVariantList Backend::searchResults() const {
    const QString needle = m_searchQuery.trimmed();
    if (needle.isEmpty())
        return {};
    QList<EventItem> matches;
    for (const auto &ev : m_events) {
        const QString cal = calendarName(ev.calendarId);
        if (ev.title.contains(needle, Qt::CaseInsensitive)
            || ev.location.contains(needle, Qt::CaseInsensitive)
            || ev.notes.contains(needle, Qt::CaseInsensitive)
            || cal.contains(needle, Qt::CaseInsensitive)) {
            matches.append(ev);
        }
    }
    std::sort(matches.begin(), matches.end(), [this](const EventItem &a, const EventItem &b) {
        if (a.date != b.date)
            return a.date < b.date;
        return parseMinutes(a.startTime, 0) < parseMinutes(b.startTime, 0);
    });
    QVariantList out;
    for (int i = 0; i < std::min<int>(matches.size(), 40); ++i)
        out.append(toVariantMap(matches[i]));
    return out;
}

void Backend::goToday() {
    m_selectedDate = m_today;
    m_miniMonth = QDate(m_today.year(), m_today.month(), 1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::goPrevious() {
    if (m_viewMode == 0)
        m_selectedDate = m_selectedDate.addDays(-1);
    else if (m_viewMode == 1)
        m_selectedDate = m_selectedDate.addDays(-7);
    else
        m_selectedDate = m_selectedDate.addMonths(-1);
    m_miniMonth = QDate(m_selectedDate.year(), m_selectedDate.month(), 1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::goNext() {
    if (m_viewMode == 0)
        m_selectedDate = m_selectedDate.addDays(1);
    else if (m_viewMode == 1)
        m_selectedDate = m_selectedDate.addDays(7);
    else
        m_selectedDate = m_selectedDate.addMonths(1);
    m_miniMonth = QDate(m_selectedDate.year(), m_selectedDate.month(), 1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::miniPrevMonth() {
    m_miniMonth = m_miniMonth.addMonths(-1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::miniNextMonth() {
    m_miniMonth = m_miniMonth.addMonths(1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::selectDate(const QString &isoDate) {
    const QDate d = QDate::fromString(isoDate, Qt::ISODate);
    if (!d.isValid())
        return;
    m_selectedDate = d;
    m_miniMonth = QDate(d.year(), d.month(), 1);
    emit viewChanged();
    emit modelChanged();
}

void Backend::clearStatus() {
    if (m_statusMessage.isEmpty())
        return;
    m_statusMessage.clear();
    m_statusIsError = false;
    emit statusChanged();
}

void Backend::setStatus(const QString &message, bool isError) {
    m_statusMessage = message;
    m_statusIsError = isError;
    emit statusChanged();
}

bool Backend::toggleCalendar(const QString &id) {
    for (auto &c : m_calendars) {
        if (c.id == id) {
            c.visible = !c.visible;
            saveToDisk();
            emitAllModels();
            return true;
        }
    }
    return false;
}

QString Backend::addCalendar(const QString &name, const QString &color) {
    const QString trimmed = name.trimmed();
    if (trimmed.isEmpty()) {
        setStatus(tr("Calendar name cannot be empty"), true);
        return {};
    }
    const QString col = isValidHexColor(color) ? color : calendarPalette().value(m_calendars.size() % 8);
    CalendarItem item;
    item.id = newId("cal");
    item.name = trimmed;
    item.color = col;
    item.visible = true;
    m_calendars.append(item);
    saveToDisk();
    emitAllModels();
    setStatus(tr("Added calendar %1").arg(trimmed));
    return item.id;
}

bool Backend::deleteCalendar(const QString &id) {
    if (m_calendars.size() <= 1) {
        setStatus(tr("At least one calendar is required"), true);
        return false;
    }
    qsizetype idx = -1;
    for (qsizetype i = 0; i < m_calendars.size(); ++i) {
        if (m_calendars[i].id == id) {
            idx = i;
            break;
        }
    }
    if (idx < 0)
        return false;
    m_calendars.removeAt(idx);
    m_events.removeIf([&](const EventItem &ev) { return ev.calendarId == id; });
    saveToDisk();
    emitAllModels();
    setStatus(tr("Calendar deleted"));
    return true;
}

QVariantMap Backend::eventById(const QString &id) const {
    for (const auto &ev : m_events)
        if (ev.id == id)
            return toVariantMap(ev);
    return {};
}

QString Backend::createEvent(const QString &calendarId, const QString &title, const QString &isoDate,
                             const QString &startTime, const QString &endTime, bool allDay,
                             const QString &location, const QString &notes) {
    const QString cleanTitle = title.trimmed();
    if (cleanTitle.isEmpty()) {
        setStatus(tr("Event title cannot be empty"), true);
        return {};
    }
    const QDate date = QDate::fromString(isoDate.trimmed(), Qt::ISODate);
    if (!date.isValid()) {
        setStatus(tr("Enter a valid date (YYYY-MM-DD)"), true);
        return {};
    }
    QString st = startTime.trimmed();
    QString et = endTime.trimmed();
    if (!allDay) {
        const QTime t1 = QTime::fromString(st, "HH:mm");
        const QTime t2 = QTime::fromString(et, "HH:mm");
        if (!t1.isValid() || !t2.isValid()) {
            setStatus(tr("Enter valid times (HH:MM)"), true);
            return {};
        }
        if (t2 <= t1) {
            setStatus(tr("End time must be after start time"), true);
            return {};
        }
        st = t1.toString("HH:mm");
        et = t2.toString("HH:mm");
    } else {
        st = "00:00";
        et = "23:59";
    }

    QString targetCal = calendarId;
    bool found = false;
    for (const auto &c : m_calendars)
        if (c.id == targetCal)
            found = true;
    if (!found && !m_calendars.isEmpty())
        targetCal = m_calendars.first().id;

    EventItem ev;
    ev.id = newId("ev");
    ev.calendarId = targetCal;
    ev.title = cleanTitle;
    ev.date = date;
    ev.startTime = st;
    ev.endTime = et;
    ev.allDay = allDay;
    ev.location = location.trimmed();
    ev.notes = notes.trimmed();
    m_events.append(ev);

    if (!saveToDisk()) {
        setStatus(tr("Failed to save calendar data"), true);
        return {};
    }
    emitAllModels();
    setStatus(tr("Event created"));
    return ev.id;
}

bool Backend::updateEvent(const QString &id, const QString &calendarId, const QString &title,
                          const QString &isoDate, const QString &startTime, const QString &endTime,
                          bool allDay, const QString &location, const QString &notes) {
    const QString cleanTitle = title.trimmed();
    if (cleanTitle.isEmpty()) {
        setStatus(tr("Event title cannot be empty"), true);
        return false;
    }
    const QDate date = QDate::fromString(isoDate.trimmed(), Qt::ISODate);
    if (!date.isValid()) {
        setStatus(tr("Enter a valid date (YYYY-MM-DD)"), true);
        return false;
    }
    QString st = startTime.trimmed();
    QString et = endTime.trimmed();
    if (!allDay) {
        const QTime t1 = QTime::fromString(st, "HH:mm");
        const QTime t2 = QTime::fromString(et, "HH:mm");
        if (!t1.isValid() || !t2.isValid()) {
            setStatus(tr("Enter valid times (HH:MM)"), true);
            return false;
        }
        if (t2 <= t1) {
            setStatus(tr("End time must be after start time"), true);
            return false;
        }
        st = t1.toString("HH:mm");
        et = t2.toString("HH:mm");
    } else {
        st = "00:00";
        et = "23:59";
    }

    for (auto &ev : m_events) {
        if (ev.id == id) {
            ev.calendarId = calendarId;
            ev.title = cleanTitle;
            ev.date = date;
            ev.startTime = st;
            ev.endTime = et;
            ev.allDay = allDay;
            ev.location = location.trimmed();
            ev.notes = notes.trimmed();
            if (!saveToDisk()) {
                setStatus(tr("Failed to save calendar data"), true);
                return false;
            }
            emitAllModels();
            setStatus(tr("Event updated"));
            return true;
        }
    }
    return false;
}

bool Backend::deleteEvent(const QString &id) {
    const qsizetype before = m_events.size();
    m_events.removeIf([&](const EventItem &ev) { return ev.id == id; });
    if (m_events.size() == before)
        return false;
    saveToDisk();
    emitAllModels();
    setStatus(tr("Event deleted"));
    return true;
}

int Backend::importIcsFile(const QString &filePath, const QString &calendarId) {
    QString path = filePath.trimmed();
    if (path.startsWith("file://"))
        path = QUrl(path).toLocalFile();
    if (path.startsWith("~/"))
        path = QDir::homePath() + path.mid(1);
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly)) {
        setStatus(tr("Could not open .ics file"), true);
        return -1;
    }

    QString targetCal = calendarId;
    bool calExists = false;
    for (const auto &c : m_calendars)
        if (c.id == targetCal)
            calExists = true;
    if (!calExists && !m_calendars.isEmpty())
        targetCal = m_calendars.first().id;

    // Unfold RFC 5545 continuation lines (CRLF or LF followed by space/tab).
    QString raw = QString::fromUtf8(file.readAll());
    raw.replace("\r\n", "\n");
    raw.replace('\r', '\n');
    const QStringList rawLines = raw.split('\n');
    QStringList lines;
    for (const QString &line : rawLines) {
        if (!lines.isEmpty() && (line.startsWith(' ') || line.startsWith('\t')))
            lines.last() += line.mid(1);
        else
            lines.append(line);
    }

    int imported = 0;
    bool inEvent = false;
    EventItem current;
    QDate endDate;
    bool hasEnd = false;

    for (const QString &line : lines) {
        if (line == "BEGIN:VEVENT") {
            inEvent = true;
            current = EventItem{};
            current.id = newId("ev");
            current.calendarId = targetCal;
            current.startTime = "09:00";
            current.endTime = "10:00";
            endDate = QDate();
            hasEnd = false;
            continue;
        }
        if (line == "END:VEVENT" && inEvent) {
            inEvent = false;
            if (!current.title.isEmpty() && current.date.isValid()) {
                if (current.allDay) {
                    current.startTime = "00:00";
                    current.endTime = "23:59";
                } else if (!hasEnd || (endDate == current.date && parseMinutes(current.endTime, 0) <= parseMinutes(current.startTime, 0))) {
                    const int s = parseMinutes(current.startTime, 9 * 60);
                    const int e = std::min(23 * 60 + 59, s + 60);
                    current.endTime = QTime(e / 60, e % 60).toString("HH:mm");
                }
                m_events.append(current);
                ++imported;
            }
            continue;
        }
        if (!inEvent)
            continue;
        const qsizetype colon = line.indexOf(':');
        if (colon < 0)
            continue;
        const QString left = line.left(colon);
        const QString value = line.mid(colon + 1);
        const QStringList params = left.split(';');
        const QString key = params.first().toUpper();
        const bool isDateOnly = left.contains("VALUE=DATE", Qt::CaseInsensitive)
                                && !left.contains("VALUE=DATE-TIME", Qt::CaseInsensitive);

        if (key == "SUMMARY") {
            current.title = unescapeIcs(value).trimmed();
        } else if (key == "LOCATION") {
            current.location = unescapeIcs(value).trimmed();
        } else if (key == "DESCRIPTION") {
            current.notes = unescapeIcs(value).trimmed();
        } else if (key == "DTSTART") {
            QDate d;
            QString t;
            if (parseIcsDateTime(value, isDateOnly, &d, &t)) {
                current.date = d;
                current.allDay = isDateOnly || value.trimmed().size() == 8;
                current.startTime = t;
            }
        } else if (key == "DTEND") {
            QDate d;
            QString t;
            if (parseIcsDateTime(value, isDateOnly, &d, &t)) {
                endDate = d;
                current.endTime = t;
                hasEnd = true;
            }
        }
    }

    if (imported > 0) {
        saveToDisk();
        emitAllModels();
        setStatus(tr("Imported %Ln events", "", imported));
    } else {
        setStatus(tr("No events found in .ics file"), true);
    }
    return imported;
}

bool Backend::exportIcsFile(const QString &filePath) {
    QString path = filePath.trimmed();
    if (path.startsWith("file://"))
        path = QUrl(path).toLocalFile();
    if (path.startsWith("~/"))
        path = QDir::homePath() + path.mid(1);
    if (path.isEmpty()) {
        setStatus(tr("Enter a destination file path"), true);
        return false;
    }

    QDir().mkpath(QFileInfo(path).absolutePath());
    QSaveFile out(path);
    out.setDirectWriteFallback(false);
    if (!out.open(QIODevice::WriteOnly | QIODevice::Truncate)) {
        setStatus(tr("Could not write .ics file"), true);
        return false;
    }

    QByteArray ics;
    ics.append("BEGIN:VCALENDAR\r\n");
    ics.append("VERSION:2.0\r\n");
    ics.append("PRODID:-//WacOS Omarchy//Calendar//EN\r\n");
    ics.append("CALSCALE:GREGORIAN\r\n");
    const QString stamp = QDateTime::currentDateTimeUtc().toString("yyyyMMdd'T'HHmmss'Z'");

    int count = 0;
    for (const auto &ev : m_events) {
        if (!isCalendarVisible(ev.calendarId))
            continue;
        ics.append("BEGIN:VEVENT\r\n");
        ics.append("UID:" + ev.id.toUtf8() + "@wacos-calendar\r\n");
        ics.append("DTSTAMP:" + stamp.toUtf8() + "\r\n");
        if (ev.allDay) {
            ics.append("DTSTART;VALUE=DATE:" + ev.date.toString("yyyyMMdd").toUtf8() + "\r\n");
            ics.append("DTEND;VALUE=DATE:" + ev.date.addDays(1).toString("yyyyMMdd").toUtf8() + "\r\n");
        } else {
            const QTime t1 = QTime::fromString(ev.startTime, "HH:mm");
            const QTime t2 = QTime::fromString(ev.endTime, "HH:mm");
            ics.append("DTSTART:" + ev.date.toString("yyyyMMdd").toUtf8() + "T"
                       + t1.toString("HHmmss").toUtf8() + "\r\n");
            ics.append("DTEND:" + ev.date.toString("yyyyMMdd").toUtf8() + "T"
                       + t2.toString("HHmmss").toUtf8() + "\r\n");
        }
        ics.append("SUMMARY:" + escapeIcs(ev.title).toUtf8() + "\r\n");
        if (!ev.location.isEmpty())
            ics.append("LOCATION:" + escapeIcs(ev.location).toUtf8() + "\r\n");
        if (!ev.notes.isEmpty())
            ics.append("DESCRIPTION:" + escapeIcs(ev.notes).toUtf8() + "\r\n");
        ics.append("END:VEVENT\r\n");
        ++count;
    }
    ics.append("END:VCALENDAR\r\n");

    if (out.write(ics) != ics.size() || !out.commit()) {
        setStatus(tr("Could not write .ics file"), true);
        return false;
    }
    setStatus(tr("Exported %Ln events", "", count));
    return true;
}

void Backend::browseForIcs(bool saveMode) {
    if (m_portalBusy)
        return;
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected()) {
        setStatus(tr("File portal unavailable — enter a path below"), true);
        return;
    }
    const QString token = "wacoscal_" + QUuid::createUuid().toString(QUuid::Id128);
    QVariantMap options;
    options.insert("handle_token", token);
    if (saveMode)
        options.insert("current_name", QStringLiteral("calendar-export.ics"));

    QDBusMessage msg = QDBusMessage::createMethodCall(
        "org.freedesktop.portal.Desktop", "/org/freedesktop/portal/desktop",
        "org.freedesktop.portal.FileChooser", saveMode ? "SaveFile" : "OpenFile");
    msg << QString() << (saveMode ? tr("Export Calendar (.ics)") : tr("Import Calendar (.ics)")) << options;

    QDBusReply<QDBusObjectPath> reply = bus.call(msg);
    if (!reply.isValid()) {
        setStatus(tr("File portal unavailable — enter a path below"), true);
        return;
    }
    m_portalHandle = reply.value().path();
    m_portalSaveMode = saveMode;
    m_portalBusy = true;
    bus.connect("org.freedesktop.portal.Desktop", m_portalHandle, "org.freedesktop.portal.Request",
                "Response", this, SLOT(onPortalResponse(uint, QVariantMap)));
}

void Backend::onPortalResponse(uint response, const QVariantMap &results) {
    if (!m_portalHandle.isEmpty()) {
        QDBusConnection::sessionBus().disconnect(
            "org.freedesktop.portal.Desktop", m_portalHandle, "org.freedesktop.portal.Request",
            "Response", this, SLOT(onPortalResponse(uint, QVariantMap)));
        m_portalHandle.clear();
    }
    m_portalBusy = false;
    if (response != 0)
        return;
    const QStringList uris = results.value("uris").toStringList();
    if (uris.isEmpty())
        return;
    const QString path = QUrl(uris.first()).toLocalFile();
    if (!path.isEmpty())
        emit filePicked(path, m_portalSaveMode);
}

bool Backend::loadFromDisk() {
    QFile file(m_dataPath);
    if (!file.exists() || !file.open(QIODevice::ReadOnly))
        return false;
    QJsonParseError err;
    const QJsonDocument doc = QJsonDocument::fromJson(file.readAll(), &err);
    if (err.error != QJsonParseError::NoError || !doc.isObject())
        return false;

    const QJsonObject root = doc.object();
    m_calendars.clear();
    for (const auto &val : root.value("calendars").toArray()) {
        const QJsonObject obj = val.toObject();
        CalendarItem c;
        c.id = obj.value("id").toString();
        c.name = obj.value("name").toString();
        c.color = obj.value("color").toString("#0A84FF");
        c.visible = obj.value("visible").toBool(true);
        if (!c.id.isEmpty() && !c.name.isEmpty())
            m_calendars.append(c);
    }
    if (m_calendars.isEmpty())
        return false;

    m_events.clear();
    for (const auto &val : root.value("events").toArray()) {
        const QJsonObject obj = val.toObject();
        EventItem ev;
        ev.id = obj.value("id").toString();
        ev.calendarId = obj.value("calendarId").toString(m_calendars.first().id);
        ev.title = obj.value("title").toString();
        ev.date = QDate::fromString(obj.value("date").toString(), Qt::ISODate);
        ev.startTime = obj.value("startTime").toString("09:00");
        ev.endTime = obj.value("endTime").toString("10:00");
        ev.allDay = obj.value("allDay").toBool(false);
        ev.location = obj.value("location").toString();
        ev.notes = obj.value("notes").toString();
        if (!ev.id.isEmpty() && !ev.title.isEmpty() && ev.date.isValid())
            m_events.append(ev);
    }
    return true;
}

bool Backend::saveToDisk() {
    QDir().mkpath(QFileInfo(m_dataPath).absolutePath());
    QSaveFile file(m_dataPath);
    file.setDirectWriteFallback(false);
    if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate))
        return false;

    QJsonArray cals;
    for (const auto &c : m_calendars) {
        QJsonObject obj;
        obj.insert("id", c.id);
        obj.insert("name", c.name);
        obj.insert("color", c.color);
        obj.insert("visible", c.visible);
        cals.append(obj);
    }
    QJsonArray evs;
    for (const auto &ev : m_events) {
        QJsonObject obj;
        obj.insert("id", ev.id);
        obj.insert("calendarId", ev.calendarId);
        obj.insert("title", ev.title);
        obj.insert("date", ev.date.toString(Qt::ISODate));
        obj.insert("startTime", ev.startTime);
        obj.insert("endTime", ev.endTime);
        obj.insert("allDay", ev.allDay);
        obj.insert("location", ev.location);
        obj.insert("notes", ev.notes);
        evs.append(obj);
    }

    QJsonObject root;
    root.insert("version", 1);
    root.insert("calendars", cals);
    root.insert("events", evs);
    const QByteArray bytes = QJsonDocument(root).toJson(QJsonDocument::Indented);
    return file.write(bytes) == bytes.size() && file.commit();
}

void Backend::seedDefaults() {
    m_calendars = {
        {"personal", tr("Personal"), "#0A84FF", true},
        {"work", tr("Work"), "#FF9F0A", true},
        {"home", tr("Home"), "#30D158", true},
    };
    const QDate t = m_today;
    m_events = {
        {"ev-welcome-1", "work", tr("Design Review"), t, "10:00", "11:00", false,
         tr("Studio Room"), tr("Walk through layout updates and keyboard shortcuts.")},
        {"ev-welcome-2", "personal", tr("Lunch Walk"), t, "12:30", "13:15", false,
         tr("Park Trail"), tr("Step away from the screen for a quick break.")},
        {"ev-welcome-3", "home", tr("Groceries"), t.addDays(1), "18:00", "19:00", false,
         tr("Market"), tr("Coffee beans, fruit, and dinner ingredients.")},
        {"ev-welcome-4", "work", tr("Release Planning"), t.addDays(3), "00:00", "23:59", true,
         QString(), tr("Review milestones for the upcoming week.")},
    };
}

void Backend::emitAllModels() {
    emit dataChanged();
    emit modelChanged();
}
