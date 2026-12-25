import AppKit
import EventKit
import Foundation

struct CalendarDraft:Equatable {
    let title:String
    let start:Date
    let duration:Int
}
func calendarDraft(_ phrase:String,now:Date=Date(),calendar:Calendar = .current)->CalendarDraft? {
    let prefixes=["добавь в календарь ","запиши в календарь ","внеси в календарь ","создай событие ","поставь встречу "]
    guard let prefix=prefixes.first(where:phrase.hasPrefix) else{return nil}
    let body=String(phrase.dropFirst(prefix.count))
    let pattern = #"^(.{2,120}) (сегодня|завтра|послезавтра) в ([0-9]{1,2})(?: ([0-9]{2}))?(?: на ([0-9]{1,3}) минут[уы]?)?$"#
    guard let re=try? NSRegularExpression(pattern:pattern),let m=re.firstMatch(in:body,range:NSRange(body.startIndex...,in:body)) else{return nil}
    func group(_ n:Int)->String?{guard let range=Range(m.range(at:n),in:body) else{return nil};return String(body[range])}
    guard let title=group(1),let day=group(2),let h=group(3).flatMap(Int.init),(0...23).contains(h) else{return nil}
    let minutes=group(4).flatMap(Int.init) ?? 0,duration=group(5).flatMap(Int.init) ?? 60
    guard (0...59).contains(minutes),(5...480).contains(duration) else{return nil}
    let offset=day=="сегодня" ? 0 : day=="завтра" ? 1 : 2
    guard let date=calendar.date(byAdding:.day,value:offset,to:calendar.startOfDay(for:now)),
          let start=calendar.date(bySettingHour:h,minute:minutes,second:0,of:date),start>now else{return nil}
    return CalendarDraft(title:title,start:start,duration:duration)
}
func calendarIntent(_ phrase:String)->Action? {
    guard ["добавь в календарь","запиши в календарь","внеси в календарь","создай событие","поставь встречу"].contains(where:{phrase==$0||phrase.hasPrefix($0+" ")}) else{return nil}
    if let draft=calendarDraft(phrase){return .calendar(draft)}
    return .clarify("Скажи название, день и время: «Добавь в календарь созвон завтра в 15:30 на 30 минут». Время должно быть в будущем.")
}
@MainActor func saveCalendarDraft(_ draft:CalendarDraft) async ->String {
    let f=DateFormatter();f.locale=Locale(identifier:"ru_RU");f.dateStyle = .long;f.timeStyle = .short
    let alert=NSAlert();NSApp.activate(ignoringOtherApps:true)
    alert.messageText="Добавить событие в календарь?"
    alert.informativeText=draft.title+"\n"+f.string(from:draft.start)+" · "+String(draft.duration)+" мин.\nБез участников и приглашений."
    alert.addButton(withTitle:"Добавить");alert.addButton(withTitle:"Отмена")
    guard alert.runModal() == .alertFirstButtonReturn else{return "Событие не добавлено."}
    do {
        let store=EKEventStore()
        guard try await store.requestWriteOnlyAccessToEvents() else{return "Нет разрешения на добавление событий в Календарь."}
        guard let target=store.defaultCalendarForNewEvents else{return "Нет календаря для новых событий."}
        let event=EKEvent(eventStore:store);event.title=draft.title;event.startDate=draft.start;event.endDate=draft.start.addingTimeInterval(Double(draft.duration)*60);event.calendar=target
        try store.save(event,span:.thisEvent,commit:true)
        return "Добавил событие «"+draft.title+"» на "+f.string(from:draft.start)+"."
    }catch{return "Не удалось создать событие. Проверь доступ к Календарю."}
}
func testCalendar(){
    var c=Calendar(identifier:.gregorian);c.timeZone=TimeZone(secondsFromGMT:0)!
    let now=c.date(from:DateComponents(year:2026,month:12,day:25,hour:12,minute:0))!
    let draft=calendarDraft("добавь в календарь созвон завтра в 15 30 на 30 минут",now:now,calendar:c)
    precondition(draft?.title=="созвон" && draft?.duration==30 && c.component(.day,from:draft!.start)==26 && c.component(.hour,from:draft!.start)==15 && c.component(.minute,from:draft!.start)==30)
    precondition(calendarDraft("запиши в календарь урок сегодня в 10",now:now,calendar:c)==nil)
    precondition(calendarDraft("запиши в календарь урок завтра в 25 99",now:now,calendar:c)==nil)
    precondition(calendarDraft("внеси в календарь хоккей послезавтра в 18",now:now,calendar:c)?.duration==60)
    precondition(calendarDraft("создай событие встреча завтра в 14 на 999 минут",now:now,calendar:c)==nil)
    print("PASS calendar intent, dates, duration and rejection of past/invalid times")
}
