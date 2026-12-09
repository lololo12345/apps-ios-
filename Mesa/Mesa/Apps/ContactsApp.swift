import Contacts
import SwiftUI

/// A contact as the desktop shows it (copied out of Contacts so it can cross threads).
struct ContactCard: Identifiable, Hashable, Sendable {
    struct Entry: Hashable, Sendable {
        let label: String
        let value: String
    }

    let id: String
    let givenName: String
    let familyName: String
    let company: String
    let phones: [Entry]
    let emails: [Entry]
    let birthday: DateComponents?
    let image: Data?

    var name: String {
        let n = [givenName, familyName].filter { !$0.isEmpty }.joined(separator: " ")
        return n.isEmpty ? (company.isEmpty ? "Sin nombre" : company) : n
    }

    var initials: String {
        let parts = [givenName, familyName].compactMap(\.first).map(String.init)
        return parts.isEmpty ? String(name.prefix(1)) : parts.joined()
    }

    var sortKey: String {
        (givenName.isEmpty ? name : givenName).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
    }

    /// Made-up people for screenshots and tests (never shown with real contacts).
    static let samples: [ContactCard] = [
        ContactCard(id: "s1", givenName: "Marta", familyName: "Ruiz", company: "Estudio Norte", phones: [Entry(label: "móvil", value: "+34 600 123 456")],
                    emails: [Entry(label: "trabajo", value: "marta@estudionorte.example")], birthday: DateComponents(month: 3, day: 14), image: nil),
        ContactCard(id: "s2", givenName: "Pablo", familyName: "Serrano", company: "", phones: [Entry(label: "móvil", value: "+34 611 222 333")],
                    emails: [], birthday: nil, image: nil),
        ContactCard(id: "s3", givenName: "Lucía", familyName: "Vega", company: "Hospital Central", phones: [Entry(label: "trabajo", value: "+34 910 000 111")],
                    emails: [Entry(label: "casa", value: "lucia.vega@correo.example")], birthday: DateComponents(month: 11, day: 2), image: nil),
        ContactCard(id: "s4", givenName: "Andrés", familyName: "Molina", company: "", phones: [Entry(label: "móvil", value: "+34 622 444 555")],
                    emails: [], birthday: nil, image: nil),
        ContactCard(id: "s5", givenName: "Carmen", familyName: "Ortega", company: "Librería Faro", phones: [Entry(label: "móvil", value: "+34 633 777 888")],
                    emails: [Entry(label: "trabajo", value: "carmen@faro.example")], birthday: DateComponents(month: 7, day: 21), image: nil),
        ContactCard(id: "s6", givenName: "Diego", familyName: "Navarro", company: "", phones: [Entry(label: "casa", value: "+34 955 123 000")],
                    emails: [], birthday: nil, image: nil),
    ]
}

@Observable
@MainActor
final class ContactsModel {
    enum Status { case unknown, loading, ready, denied }

    /// Sorted once when they arrive (with their search text folded once), not on every redraw: with a
    /// real address book of hundreds of people, sorting and folding every name per frame was noticeable.
    var contacts: [ContactCard] = [] {
        didSet {
            let es = Locale(identifier: "es_ES")
            func fold(_ t: String) -> String { t.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: es) }
            index = contacts
                .map { c in (c, c.sortKey, fold(c.name) + "\n" + fold(c.company), c.phones.map { $0.value.replacingOccurrences(of: " ", with: "") }) }
                .sorted { $0.1 < $1.1 }
                .map { (card: $0.0, text: $0.2, phones: $0.3) }
            lastQuery = nil
        }
    }
    var search = ""
    var selected: String?
    var status = Status.unknown

    @ObservationIgnored private var index: [(card: ContactCard, text: String, phones: [String])] = []
    @ObservationIgnored private var lastQuery: String?
    @ObservationIgnored private var lastResult: [ContactCard] = []

    var filtered: [ContactCard] {
        let q = search.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES")).trimmingCharacters(in: .whitespaces)
        if q == lastQuery { return lastResult }
        let digits = q.replacingOccurrences(of: " ", with: "")
        let result = q.isEmpty ? index.map(\.card)
            : index.filter { $0.text.contains(q) || $0.phones.contains { $0.contains(digits) } }.map(\.card)
        lastQuery = q
        lastResult = result
        return result
    }

    func load() {
        guard status == .unknown else { return }
        if LaunchOptions.isUITesting {
            contacts = ContactCard.samples
            selected = filtered.first?.id
            status = .ready
            return
        }
        status = .loading
        Task {
            let store = CNContactStore()
            var granted = CNContactStore.authorizationStatus(for: .contacts) == .authorized
                || CNContactStore.authorizationStatus(for: .contacts) == .limited
            if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
                granted = (try? await store.requestAccess(for: .contacts)) ?? false
            }
            guard granted else {
                withAnimation(.smooth) { status = .denied }
                return
            }
            let cards = await Task.detached(priority: .userInitiated) { Self.fetch() }.value
            withAnimation(.smooth) {
                contacts = cards
                selected = filtered.first?.id
                status = .ready
            }
        }
    }

    nonisolated private static func fetch() -> [ContactCard] {
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey, CNContactFamilyNameKey, CNContactOrganizationNameKey, CNContactPhoneNumbersKey,
            CNContactEmailAddressesKey, CNContactBirthdayKey, CNContactThumbnailImageDataKey,
        ].map { $0 as CNKeyDescriptor }
        var out: [ContactCard] = []
        let request = CNContactFetchRequest(keysToFetch: keys)
        try? CNContactStore().enumerateContacts(with: request) { c, _ in
            func label(_ raw: String?) -> String { raw.map { CNLabeledValue<NSString>.localizedString(forLabel: $0) } ?? "" }
            out.append(ContactCard(
                id: c.identifier, givenName: c.givenName, familyName: c.familyName, company: c.organizationName,
                phones: c.phoneNumbers.map { .init(label: label($0.label), value: $0.value.stringValue) },
                emails: c.emailAddresses.map { .init(label: label($0.label), value: $0.value as String) },
                birthday: c.birthday, image: c.thumbnailImageData))
        }
        return out
    }
}

struct ContactsWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.contactsModel(for: window.id)
        let list = m.filtered
        HStack(spacing: 0) {
            DeskSidebar(width: 250) {
                DeskSearchField(id: "contacts.search", text: m.search, placeholder: "Buscar", target: .contactSearch(window.id))
                    .padding(.bottom, 4)
                DeskScroll(id: "contacts.list") {
                    VStack(spacing: 1) {
                        ForEach(list) { c in
                            DeskRow(id: "contact.\(c.id)", selected: m.selected == c.id, tint: AppID.contacts.tint, action: {
                                withAnimation(.snappy(duration: 0.2)) { m.selected = c.id }
                            }) {
                                HStack(spacing: 8) {
                                    Avatar(card: c, size: 26)
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(c.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                        if !c.company.isEmpty { Text(c.company).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            Group {
                switch m.status {
                case .unknown, .loading:
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("Leyendo los contactos del iPhone…").font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .denied:
                    DeskEmpty(symbol: "person.crop.circle.badge.exclamationmark", title: "Sin acceso a los contactos",
                              message: "Permítelo en Ajustes del iPhone → Mesa → Contactos.")
                case .ready:
                    if let c = list.first(where: { $0.id == m.selected }) ?? list.first {
                        ContactDetail(card: c).id(c.id).transition(.opacity.combined(with: .move(edge: .trailing)))
                    } else {
                        DeskEmpty(symbol: "person.2", title: m.search.isEmpty ? "No hay contactos" : "Sin resultados")
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .belowToolbar()
        }
        .onAppear { m.load() }
    }
}

private struct Avatar: View {
    let card: ContactCard
    let size: CGFloat

    var body: some View {
        Group {
            if let image = AvatarImages.image(card) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                let hue = Double(card.name.unicodeScalars.reduce(0) { $0 + Int($1.value) } % 360) / 360
                ZStack {
                    LinearGradient(colors: [Color(hue: hue, saturation: 0.35, brightness: 0.85), Color(hue: hue, saturation: 0.55, brightness: 0.55)],
                                   startPoint: .top, endPoint: .bottom)
                    Text(card.initials).font(.system(size: size * 0.4, weight: .semibold, design: .rounded)).foregroundStyle(.white)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

private struct ContactDetail: View {
    let card: ContactCard

    var body: some View {
        DeskScroll(id: "contacts.detail") {
            VStack(spacing: 16) {
                Avatar(card: card, size: 96)
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 4)
                VStack(spacing: 4) {
                    Text(card.name).font(.system(size: 24, weight: .bold))
                    if !card.company.isEmpty { Text(card.company).font(.system(size: 14)).foregroundStyle(.secondary) }
                }
                HStack(spacing: 10) {
                    if let phone = card.phones.first {
                        action("Llamar", "phone.fill", "tel:\(phone.value.filter { $0.isNumber || $0 == "+" })")
                        action("Mensaje", "message.fill", "sms:\(phone.value.filter { $0.isNumber || $0 == "+" })")
                    }
                    if let mail = card.emails.first {
                        action("Correo", "envelope.fill", "mailto:\(mail.value)")
                    }
                }
                VStack(spacing: 0) {
                    ForEach(Array(card.phones.enumerated()), id: \.offset) { _, p in field(p.label.isEmpty ? "teléfono" : p.label, p.value) }
                    ForEach(Array(card.emails.enumerated()), id: \.offset) { _, e in field(e.label.isEmpty ? "correo" : e.label, e.value) }
                    if let b = card.birthday, let month = b.month, let day = b.day {
                        let date = Calendar.current.date(from: DateComponents(year: 2000, month: month, day: day)) ?? Date()
                        field("cumpleaños", date.formatted(.dateTime.day().month(.wide).locale(DeskDate.locale)))
                    }
                }
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.primary.opacity(0.05)))
                .frame(maxWidth: 460)
            }
            .padding(24)
            .frame(maxWidth: .infinity)
        }
    }

    private func field(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 14)).foregroundStyle(AppID.contacts.tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.primary.opacity(0.07)).frame(height: 0.5).padding(.leading, 14) }
    }

    /// Calls, messages and mail happen on the iPhone (Mesa hands the link to iOS).
    private func action(_ title: String, _ symbol: String, _ link: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: symbol).font(.system(size: 16, weight: .semibold))
                .frame(width: 44, height: 36)
                .background(Capsule().fill(AppID.contacts.tint.opacity(0.18)))
            Text(title).font(.system(size: 11))
        }
        .foregroundStyle(AppID.contacts.tint)
        .contentShape(Rectangle())
        .onDeskClick("contacts.action.\(title)") {
            guard let url = URL(string: link) else { return }
            UIApplication.shared.open(url)
            Desk.shared.notify(.contacts, "\(title) en el iPhone", card.name)
        }
    }
}

/// Contact photos decoded once (not on every redraw of the list).
@MainActor
private enum AvatarImages {
    static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 400
        return c
    }()

    static func image(_ card: ContactCard) -> UIImage? {
        guard let data = card.image else { return nil }
        let key = "\(card.id)#\(data.count)" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: key)
        return image
    }
}
