/// Word patterns from shared/rules/device-reads.json.
public struct DeviceReadRules: Decodable, Sendable {
    let frequency: String
    let duration: String
    let unused: String
    let notUnused: String
    let paymentDate: String
}
