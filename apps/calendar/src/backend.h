#pragma once

#include <QDate>
#include <QObject>
#include <QString>
#include <QVariantList>
#include <QVariantMap>

// Local calendar data store, view navigation state, search, and .ics import/export.
class Backend : public QObject {
    Q_OBJECT
    // 0 = Day, 1 = Week, 2 = Month
    Q_PROPERTY(int viewMode READ viewMode WRITE setViewMode NOTIFY viewChanged)
    Q_PROPERTY(QString selectedDateIso READ selectedDateIso NOTIFY viewChanged)
    Q_PROPERTY(QString headerTitle READ headerTitle NOTIFY viewChanged)
    Q_PROPERTY(QString miniMonthTitle READ miniMonthTitle NOTIFY viewChanged)
    Q_PROPERTY(QString searchQuery READ searchQuery WRITE setSearchQuery NOTIFY searchChanged)
    Q_PROPERTY(QString statusMessage READ statusMessage NOTIFY statusChanged)
    Q_PROPERTY(bool statusIsError READ statusIsError NOTIFY statusChanged)
    Q_PROPERTY(QString dataPath READ dataPath CONSTANT)
    Q_PROPERTY(QString defaultExportPath READ defaultExportPath CONSTANT)
    Q_PROPERTY(QStringList calendarPalette READ calendarPalette CONSTANT)

    Q_PROPERTY(QVariantList calendars READ calendars NOTIFY dataChanged)
    Q_PROPERTY(QVariantList miniMonthDays READ miniMonthDays NOTIFY modelChanged)
    Q_PROPERTY(QVariantList monthGridDays READ monthGridDays NOTIFY modelChanged)
    Q_PROPERTY(QVariantList weekDays READ weekDays NOTIFY modelChanged)
    Q_PROPERTY(QVariantList dayEvents READ dayEvents NOTIFY modelChanged)
    Q_PROPERTY(QVariantList dayAllDayEvents READ dayAllDayEvents NOTIFY modelChanged)
    Q_PROPERTY(QVariantList searchResults READ searchResults NOTIFY modelChanged)
    Q_PROPERTY(QVariantList hours READ hours CONSTANT)
    Q_PROPERTY(int currentMinuteOfDay READ currentMinuteOfDay NOTIFY timeTicked)

public:
    struct CalendarItem {
        QString id;
        QString name;
        QString color;
        bool visible = true;
    };

    struct EventItem {
        QString id;
        QString calendarId;
        QString title;
        QDate date;
        QString startTime; // "HH:MM"
        QString endTime;   // "HH:MM"
        bool allDay = false;
        QString location;
        QString notes;
    };

    explicit Backend(const QString &dataFilePath = {}, const QDate &initialToday = {}, QObject *parent = nullptr);

    int viewMode() const { return m_viewMode; }
    void setViewMode(int mode);

    QString selectedDateIso() const { return m_selectedDate.toString(Qt::ISODate); }
    QString headerTitle() const;
    QString miniMonthTitle() const;

    QString searchQuery() const { return m_searchQuery; }
    void setSearchQuery(const QString &query);

    QString statusMessage() const { return m_statusMessage; }
    bool statusIsError() const { return m_statusIsError; }
    QString dataPath() const { return m_dataPath; }
    QString defaultExportPath() const;
    QStringList calendarPalette() const;

    QVariantList calendars() const;
    QVariantList miniMonthDays() const;
    QVariantList monthGridDays() const;
    QVariantList weekDays() const;
    QVariantList dayEvents() const;
    QVariantList dayAllDayEvents() const;
    QVariantList searchResults() const;
    QVariantList hours() const;
    int currentMinuteOfDay() const;

    Q_INVOKABLE void goToday();
    Q_INVOKABLE void goPrevious();
    Q_INVOKABLE void goNext();
    Q_INVOKABLE void miniPrevMonth();
    Q_INVOKABLE void miniNextMonth();
    Q_INVOKABLE void selectDate(const QString &isoDate);
    Q_INVOKABLE void clearStatus();

    Q_INVOKABLE bool toggleCalendar(const QString &id);
    Q_INVOKABLE QString addCalendar(const QString &name, const QString &color);
    Q_INVOKABLE bool deleteCalendar(const QString &id);

    Q_INVOKABLE QVariantMap eventById(const QString &id) const;
    Q_INVOKABLE QString createEvent(const QString &calendarId, const QString &title, const QString &isoDate,
                                    const QString &startTime, const QString &endTime, bool allDay,
                                    const QString &location, const QString &notes);
    Q_INVOKABLE bool updateEvent(const QString &id, const QString &calendarId, const QString &title,
                                 const QString &isoDate, const QString &startTime, const QString &endTime,
                                 bool allDay, const QString &location, const QString &notes);
    Q_INVOKABLE bool deleteEvent(const QString &id);

    Q_INVOKABLE int importIcsFile(const QString &filePath, const QString &calendarId = {});
    Q_INVOKABLE bool exportIcsFile(const QString &filePath);
    Q_INVOKABLE void browseForIcs(bool saveMode);

signals:
    void viewChanged();
    void dataChanged();
    void modelChanged();
    void searchChanged();
    void statusChanged();
    void timeTicked();
    void filePicked(const QString &path, bool saveMode);

private slots:
    void onPortalResponse(uint response, const QVariantMap &results);

private:
    bool loadFromDisk();
    bool saveToDisk();
    void seedDefaults();
    void setStatus(const QString &message, bool isError = false);
    QString calendarColor(const QString &calendarId) const;
    QString calendarName(const QString &calendarId) const;
    bool isCalendarVisible(const QString &calendarId) const;
    QVariantMap toVariantMap(const EventItem &ev) const;
    QDate startOfWeek(const QDate &d) const;
    int parseMinutes(const QString &hhmm, int fallback) const;
    void emitAllModels();

    QString m_dataPath;
    QDate m_today;
    QDate m_selectedDate;
    QDate m_miniMonth;
    int m_viewMode = 2; // Month view default like macOS Calendar
    QString m_searchQuery;
    QString m_statusMessage;
    bool m_statusIsError = false;
    bool m_portalBusy = false;
    bool m_portalSaveMode = false;
    QString m_portalHandle;

    QList<CalendarItem> m_calendars;
    QList<EventItem> m_events;
};
