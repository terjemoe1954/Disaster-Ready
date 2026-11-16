import Foundation

struct HouseholdPlanSuggestionStep: Identifiable, Equatable {
    let id: String
    let title: String
    let detail: String
}

/// A read-only draft from the household's own entries; never chooses or validates a destination.
enum HouseholdPlanSuggestion {
    static func steps(plan: HouseholdPlan, household: HouseholdProfile, language: AppLanguage) -> [HouseholdPlanSuggestionStep] {
        func text(_ en: String, _ nb: String, _ th: String) -> String {
            L10n.pick(language: language, english: en, norwegian: nb, thai: th)
        }
        func nonempty(_ value: String?) -> String? {
            guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return value
        }
        let meeting = nonempty(plan.reunionPoint)
        let destination = nonempty(plan.evacuationDestination) ?? nonempty(plan.alternativeAccommodation) ?? nonempty(plan.familyFriendLocation) ?? nonempty(plan.secondaryHome)
        let buddy = nonempty(household.preparednessBuddy)
        return [
            .init(id: "people", title: text("Look after each other", "Ta vare på hverandre", "ดูแลกันและกัน"), detail: household.hasSpecialAssistanceNeeds
                ? text("We agree who helps those who need assistance, and arrange transport early. We follow current instructions from authorities.", "Vi avtaler hvem som hjelper dem som trenger bistand, og planlegger transport tidlig. Vi følger aktuelle råd fra myndighetene.", "เราตกลงว่าใครจะช่วยผู้ที่ต้องการความช่วยเหลือและเตรียมการเดินทางล่วงหน้า พร้อมทำตามคำแนะนำของทางการ")
                : text("We check that everyone in the household is accounted for, help those who need it, and follow current instructions from authorities.", "Vi får oversikt over alle i husstanden, hjelper dem som trenger det og følger aktuelle råd fra myndighetene.", "เราตรวจสอบว่าทุกคนในครัวเรือนอยู่ที่ใด ช่วยผู้ที่ต้องการ และทำตามคำแนะนำของทางการ")),
            .init(id: "meeting", title: text("Meet up", "Møtes", "นัดพบกัน"), detail: meeting.map {
                text("Our noted meeting place: \($0). We agree how to get in touch if we cannot meet there.", "Vår noterte møteplass: \($0). Vi avtaler hvordan vi får kontakt hvis vi ikke kan møtes der.", "จุดนัดพบที่บันทึกไว้: \($0) เราตกลงวิธีติดต่อหากไปพบกันที่นั่นไม่ได้")
            } ?? text("We choose a meeting place everyone knows, and an alternative if it cannot be used.", "Vi velger en møteplass alle kjenner, og et alternativ hvis den ikke kan brukes.", "เราเลือกจุดนัดพบที่ทุกคนรู้จักและจุดสำรองหากใช้ไม่ได้")),
            .init(id: "destination", title: text("Stay and travel safely", "Opphold og transport", "ที่พักและการเดินทาง"), detail: destination.map {
                text("Our noted alternative: \($0). We confirm that the place and journey are suitable for the actual event.", "Vårt noterte alternativ: \($0). Vi bekrefter at stedet og reisen passer ved den aktuelle hendelsen.", "สถานที่สำรองที่บันทึกไว้: \($0) เราตรวจสอบว่าสถานที่และการเดินทางเหมาะกับเหตุการณ์จริง")
            } ?? text("We agree on a warm, accessible place to stay and how everyone can get there. We check current official advice before travelling.", "Vi avtaler et varmt, tilgjengelig sted å bo og hvordan alle kommer seg dit. Vi sjekker aktuelle råd fra myndighetene før vi reiser.", "เราตกลงเรื่องที่พักที่อบอุ่น เข้าถึงได้ และการเดินทางของทุกคน พร้อมตรวจสอบคำแนะนำของทางการก่อนเดินทาง")),
            .init(id: "contact", title: text("Keep in touch", "Holde kontakt", "ติดต่อกัน"), detail: buddy.map {
                text("Our noted preparedness buddy: \($0). We agree how to share updates. Phone numbers and addresses are under Contacts.", "Vår noterte beredskapsvenn: \($0). Vi avtaler hvordan vi deler beskjeder. Telefonnumre og adresser ligger under Kontakter.", "เพื่อนเตรียมพร้อมที่บันทึกไว้: \($0) เราตกลงวิธีส่งข่าว หมายเลขโทรศัพท์และที่อยู่ดูได้ในรายชื่อติดต่อ")
            } ?? text("We agree on a contact outside the household and save phone numbers and addresses under Contacts. We keep important numbers on paper too.", "Vi avtaler en kontakt utenfor husstanden og lagrer telefonnumre og adresser under Kontakter. Vi har også viktige numre på papir.", "เราตกลงเลือกผู้ติดต่อนอกครัวเรือนและบันทึกหมายเลขกับที่อยู่ พร้อมเก็บหมายเลขสำคัญไว้บนกระดาษ"))
        ]
    }
}
