import Foundation
import AppKit

func musicIntent(_ body:String,_ raw:String)->Action?{
    guard !body.hasPrefix("не "),!explicitInformationQuestion(body) else{return nil}
    let n=normalized(body)
    // Explicit "my favorite track NAME" never falls through to a catalog search.
    if n.hasPrefix("включи мой любимый трек ") || n.hasPrefix("вруби мой любимый трек ") || n.hasPrefix("поставь мой любимый трек ") || n.hasPrefix("включи мою любимую песню ") {
        if let m=try? NSRegularExpression(pattern:#"(?i)(?:мой любимый трек|мою любимую песню)\s+(.+)$"#),let match=m.firstMatch(in:raw,range:NSRange(raw.startIndex...,in:raw)),let r=Range(match.range(at:1),in:raw){
            let title=String(raw[r]).trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"“”\"?!")))
            if (2...180).contains(title.count){return .favoriteTrack(title)}
        }
        return .clarify("Назови точный любимый трек.")
    }
    if ["включи музыку из любимых песен","включи музыку в любимых песнях","вруби музыку из любимых песен","включи музыку из избранных песен","включи мою любимую музыку"].contains(n){return .favoriteMusic(true)}
    for prefix in ["поищи музыку ","найди музыку ","подбери музыку ","поставь музыку ","включи музыку ","вруби музыку "] where n.hasPrefix(prefix){
        let q=String(n.dropFirst(prefix.count))
        if !q.isEmpty,q.count<=160,!q.contains("любим"),!q.contains("избран"){return .musicSearch(q)}
    }
    let wantsMusic=["apple music","эпл мюзик","епл мюзик","эпл мьюзик","епл мьюзик","apple мюзик","любимые песни","любимые треки","избранные песни","любимых песнях","любимых треках","избранных песнях","песню ","трек ","композицию "].contains(where:n.contains)
    guard wantsMusic else{return nil}
    let play=["включи","вруби","запусти","поставь"].contains{n==$0||n.hasPrefix($0+" ")}
    let search=["найди","поищи","открой","покажи","найдешь","откроешь"].contains{n==$0||n.hasPrefix($0+" ")}
    guard play || search else{return nil}
    // A named track takes precedence over a playlist command. Keep the title verbatim.
    let favoriteScope = #"(?i)\s+(?:в|из|среди)\s+(?:моих\s+)?(?:любимых\s+(?:песнях|песен|треках|треков)|избранных\s+(?:песнях|песен|треках|треков)|избранного)\b"#
    let scoped=raw.range(of:favoriteScope,options:.regularExpression) != nil
    let cleaned=raw.replacingOccurrences(of:favoriteScope,with:"",options:.regularExpression)
    let pattern = #"(?i)(?:песню|трек|композицию)\s+(?:под\s+названием\s+)?(.+)$"#
    if let re=try? NSRegularExpression(pattern:pattern),let m=re.firstMatch(in:cleaned,range:NSRange(cleaned.startIndex...,in:cleaned)),let range=Range(m.range(at:1),in:cleaned){
        var query=String(cleaned[range]).trimmingCharacters(in:.whitespacesAndNewlines.union(CharacterSet(charactersIn:"“”\"?!")))
        for suffix in [" в apple music"," в эпл мюзик"," в епл мюзик"," в эпл мьюзик"] where query.lowercased().hasSuffix(suffix){query=String(query.dropLast(suffix.count));break}
        if query.count>=2,query.count<=180{return play ? (scoped ? .favoriteTrack(query):.musicTrack(query)):.musicSearch(query)}
    }
    if ["любимые песни","любимые треки","избранные песни","избранные треки"].contains(where:n.contains){return .favoriteMusic(play)}
    return nil
}
let favoriteMusicScript="""
on run argv
    set shouldPlay to item 1 of argv
    tell application id "com.apple.Music"
        activate
        repeat with wanted in {"Favorite Songs", "Favourite Songs", "Любимые песни", "Избранные песни", "Улюблені пісні", "Ulubione utwory"}
            set choices to every user playlist whose name is (wanted as text)
            if (count choices) is 1 then
                set targetPlaylist to item 1 of choices
                reveal targetPlaylist
                if shouldPlay is "play" then
                    play targetPlaylist
                    return "PLAYLIST_PLAY"
                end if
                return "PLAYLIST_OPEN"
            end if
        end repeat
        set favorites to every track of library playlist 1 whose favorited is true
        if (count favorites) is 0 then return "MISSING"
        set targetTrack to item 1 of favorites
        reveal targetTrack
        if shouldPlay is "play" then
            play targetTrack once true
            return "TRACK_PLAY"
        end if
        return "TRACK_OPEN"
    end tell
end run
"""
let exactTrackScript="""
on run argv
    set targetTitle to item 1 of argv
    set targetArtist to item 2 of argv
    set favoriteOnly to item 3 of argv
    tell application id "com.apple.Music"
        activate
        if targetArtist is "" then
            set matches to every track of library playlist 1 whose name is targetTitle
        else
            set matches to every track of library playlist 1 whose name is targetTitle and artist is targetArtist
        end if
        if favoriteOnly is "yes" then
            set filtered to {}
            repeat with candidate in matches
                if favorited of candidate is true then set end of filtered to candidate
            end repeat
            set matches to filtered
        end if
        if (count matches) is 0 then return "MISSING"
        if (count matches) > 1 then return "AMBIGUOUS"
        set selectedTrack to item 1 of matches
        reveal selectedTrack
        play selectedTrack once true
        return "OK"
    end tell
end run
"""
@MainActor func openFavorites(_ play:Bool) async ->String{
    let result=await Task.detached{readTool("/usr/bin/osascript",["-e",favoriteMusicScript,play ? "play":"open"])}.value
    switch result{
    case "PLAYLIST_PLAY":return "Включил твой плейлист любимых песен."
    case "PLAYLIST_OPEN":return "Открыл любимые песни в Music."
    case "TRACK_PLAY":return "Отдельного плейлиста не нашёл. Включил первый понравившийся трек из твоей медиатеки."
    case "TRACK_OPEN":return "Отдельного плейлиста не нашёл. Показал первый любимый трек из твоей медиатеки."
    case "MISSING":return "В твоей медиатеке не найден плейлист любимых песен или отмеченный любимый трек."
    default:return "Не удалось получить доступ к любимым песням. Разреши Jarvis автоматизацию Music в настройках macOS."
    }
}
@MainActor func playExactLibraryTrack(_ query:String,favoritesOnly:Bool=false) async ->String{
    var title=query,artist=""
    if let r=query.range(of:" исполнителя ",options:.caseInsensitive,range:nil,locale:nil){
        title=String(query[..<r.lowerBound]);artist=String(query[r.upperBound...])
    }
    let result=await Task.detached{readTool("/usr/bin/osascript",["-e",exactTrackScript,title,artist,favoritesOnly ? "yes":"no"])}.value
    switch result{
    case "OK":return "Включил «"+title+"» из твоей медиатеки."
    case "AMBIGUOUS":return "В медиатеке несколько треков «"+title+"». Назови исполнителя."
    case "MISSING":if favoritesOnly{return "Не нашёл этот трек среди любимых песен. Назови исполнителя или попроси поискать во всей медиатеке."};return "В твоей медиатеке точного трека нет. "+(await openAppleMusicSearch(query))
    default:if favoritesOnly{return "Нет доступа к любимым песням в Music. Проверь разрешение автоматизации."};return "Нет доступа к управлению Music. "+(await openAppleMusicSearch(query))
    }
}
func testMusicLibrary(){
    precondition(parse("Джарвис открой пожалуйста в Apple Music любимые песни",voice:true) == .favoriteMusic(false))
    precondition(parse("Джарвис открой любимые песни",voice:true) == .favoriteMusic(false))
    precondition(parse("Джарвис включи любимые песни",voice:true) == .favoriteMusic(true))
    precondition(parse("Джарвис включи песню Hands Up",voice:true) == .musicTrack("Hands Up"))
    precondition(parse("Джарвис найди в Apple Music песню Фары",voice:true) == .musicSearch("Фары"))
    precondition(parse("Джарвис включи песню Оружие",voice:true) == .musicTrack("Оружие"))
    precondition(parse("Джарвис включи трек Hands Up в любимых песнях",voice:true) == .favoriteTrack("Hands Up"))
    precondition(parse("Джарвис включи трек в любимых песнях Фары",voice:true) == .favoriteTrack("Фары"))
    precondition(parse("Джарвис включи песню Оружие из моих любимых песен",voice:true) == .favoriteTrack("Оружие"))
    print("PASS fresh music intent: favorites, exact song title and catalog search")
}
