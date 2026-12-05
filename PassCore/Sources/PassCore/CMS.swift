import Foundation

/// Whatever holds the private key. It gets the bytes to sign and returns an RSA PKCS#1 v1.5 SHA-256 signature.
public protocol PassSigner {
    func sign(_ message: Data) throws -> Data
}

/// Builds the detached PKCS#7 signature Wallet wants in the `signature` file.
public enum CMS {
    static let signedData = "1.2.840.113549.1.7.2"
    static let data = "1.2.840.113549.1.7.1"
    static let sha256 = "2.16.840.1.101.3.4.2.1"
    static let rsaEncryption = "1.2.840.113549.1.1.1"
    static let attrContentType = "1.2.840.113549.1.9.3"
    static let attrMessageDigest = "1.2.840.113549.1.9.4"
    static let attrSigningTime = "1.2.840.113549.1.9.5"

    public static func detachedSignature(
        over content: Data,
        certificateDER: Data,
        intermediateDER: Data,
        signer: PassSigner,
        signingDate: Date = Date()
    ) throws -> Data {
        let certificate = try CertificateInfo(der: certificateDER)
        let digestAlgorithm = DER.sequence([DER.oid(sha256), DER.null])

        let attributes = DER.setOf([
            DER.sequence([DER.oid(attrContentType), DER.setOf([DER.oid(data)])]),
            DER.sequence([DER.oid(attrSigningTime), DER.setOf([DER.utcTime(signingDate)])]),
            DER.sequence([DER.oid(attrMessageDigest), DER.setOf([DER.octetString(Hashing.sha256(content))])])
        ])
        // The signature covers the attributes as a plain SET. Inside SignerInfo the same bytes wear an [0] tag.
        let signature = try signer.sign(attributes)
        var taggedAttributes = attributes
        taggedAttributes[taggedAttributes.startIndex] = 0xA0

        let signerInfo = DER.sequence([
            DER.smallInteger(1),
            DER.sequence([certificate.issuerRaw, certificate.serialRaw]),
            digestAlgorithm,
            taggedAttributes,
            DER.sequence([DER.oid(rsaEncryption), DER.null]),
            DER.octetString(signature)
        ])

        let signed = DER.sequence([
            DER.smallInteger(1),
            DER.setOf([digestAlgorithm]),
            DER.sequence([DER.oid(data)]),
            DER.tlv(0xA0, DER.join([certificateDER, intermediateDER])),
            DER.setOf([signerInfo])
        ])

        return DER.sequence([DER.oid(signedData), DER.tlv(0xA0, signed)])
    }
}
