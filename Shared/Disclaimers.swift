import Foundation

/// Plain-language disclaimers shown in the app and on the vet report.
enum Disclaimers {
    /// Short version for the vet report and small spaces.
    static let goals = "Goals are general guidance, not veterinary advice."

    /// About exercise science in general. Kept honest: there is no established
    /// scientific standard for how much exercise a dog needs.
    static let exercise = """
    There's no single, scientifically proven amount of exercise every dog needs. \
    Research on dog activity is still limited, and most published recommendations, \
    including breed guidelines, are based on expert opinion rather than studies. \
    Needs vary with age, breed, size, health and temperament. LOKI's suggested goals \
    are general starting points from common veterinary and pet-care guidance, not a \
    diagnosis or a prescription. Ask your veterinarian what's right for your dog, \
    especially for puppies, seniors, flat-faced breeds and dogs with health conditions.
    """
}
