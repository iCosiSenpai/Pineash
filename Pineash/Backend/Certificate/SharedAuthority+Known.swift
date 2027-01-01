//
//  SharedAuthority+Known.swift
//  Pineash
//

import Foundation

extension SharedAuthority {
    /// Public certificates only, used to detect what the device still trusts.
    static let all: [SharedAuthority] = [
        .init(
            id: "4.2.1",
            name: "mkcert qaq@kesiai.local",
            isPrivateKeyPublic: true,
            certificate: Data(base64Encoded: """
            MIIEiTCCAvGgAwIBAgIQEyAaeQIa3nhJBBk9QktD5jANBgkqhkiG9w0BAQsFADBd
            MR4wHAYDVQQKExVta2NlcnQgZGV2ZWxvcG1lbnQgQ0ExGTAXBgNVBAsMEHFhcUBr
            ZXNpYWkubG9jYWwxIDAeBgNVBAMMF21rY2VydCBxYXFAa2VzaWFpLmxvY2FsMB4X
            DTI1MDkxNTE1MzMwOVoXDTM1MDkxNTE1MzMwOVowXTEeMBwGA1UEChMVbWtjZXJ0
            IGRldmVsb3BtZW50IENBMRkwFwYDVQQLDBBxYXFAa2VzaWFpLmxvY2FsMSAwHgYD
            VQQDDBdta2NlcnQgcWFxQGtlc2lhaS5sb2NhbDCCAaIwDQYJKoZIhvcNAQEBBQAD
            ggGPADCCAYoCggGBALAqhANsdcefv9MEuZ7cWNlP3i1fZG/6SlXmuoe8mk70ZcI3
            rlfoRGNwTPLBkKAIOTrYP+VRsF8oW3qJysyYzHU4E0Ul5johXZ2FVcb9oneWnp6N
            UA47hHjFGFE/4yz6ktazn6A1PBxwY69sSvE5xOhJ9p/2OhLDlEwhEiLP1S2t20lo
            3vEk/cp9qLtyMpVt6hHokyuL5ThP3kqCAomG2lCFJ8qVODq69Sh7/nZYtnfItq34
            uICxHMWZIzjDhBnFxOyfOi+v0zDQBEIrLH8uawLM5STu+ySbqdjQ0rtxcisbbuNi
            npgkrpuIElQFBrNCdsBbBkpuXLZfO4842ZzUJUzJqcUE2NFRP9LGLgHVFWabnyye
            ysYy+b0tPH6SIaYBrToMBJGq2WdrtGOCLnCKwLSR3wiw5kQ2+t0pgMq9wDa1VUOk
            XAGjAikKMQehQkU+yxGC924X+8sGau6WDDF66eukaYpWxwvHS6r8kiKpmILgQweS
            Vodmn3oMfBcoAcHKdwIDAQABo0UwQzAOBgNVHQ8BAf8EBAMCAgQwEgYDVR0TAQH/
            BAgwBgEB/wIBADAdBgNVHQ4EFgQUCg/G+waBCXwrN9pxWY4Mjq3wMokwDQYJKoZI
            hvcNAQELBQADggGBAJUf2dSK3z1VfDU4vj1BudaMz+lGToSz7zMre5SB5osMPa6I
            +vdkd4IEv/LCMZfMcC6tZsFFewaJxsQ2khfL34giyCYhuRHRqMqUe4GSOZYBnmqk
            Pq+wfg65WhD79ECgxprE1HV9jp8XlmDDUKUAfg25lkISsMFPHvLOcfBjnRa9LUbx
            O4sbCwSEn12h1eIEAGX3CUOxyqvBYG8sh4+LmcEMGMqja7Q5+XRhBgW1B4xesUa+
            tYb0oH0FSnq4vAyfnOsJyk58xxlb7iK729GwtLKW4ljEI6PH+reNYwVdILqIYI2R
            97281U2WIB4ZHwi3QQRP422smCTsedRCRVGxfdywm2roZVJqfPmqqsYVdkpeVkN7
            6XWH8mM2VoQlK+FbDpul+q71JpizUvHmFAklMB0CTnHudg2uRz18F5F1bANfvlE4
            JgUvVbM8HmrD9eGH+/KgoGp/yGlnRYHwSspf/McUs4Qu90DLQ2c4CIDroCYk0YrX
            pzqJn1DksZBrTv3ZJg==
            """, options: .ignoreUnknownCharacters) ?? Data(),
        ),
        .init(
            id: "4.2.2",
            name: "Asspp Local Installation CA",
            isPrivateKeyPublic: false,
            certificate: Data(base64Encoded: """
            MIIEPDCCAqSgAwIBAgIUNHHe0HZpMhFxIewxj7I6WQZaYkAwDQYJKoZIhvcNAQEL
            BQAwNjEOMAwGA1UECgwFQXNzcHAxJDAiBgNVBAMMG0Fzc3BwIExvY2FsIEluc3Rh
            bGxhdGlvbiBDQTAeFw0yNjEwMjAwMzA2NTJaFw0zNjEwMTcwMzA2NTJaMDYxDjAM
            BgNVBAoMBUFzc3BwMSQwIgYDVQQDDBtBc3NwcCBMb2NhbCBJbnN0YWxsYXRpb24g
            Q0EwggGiMA0GCSqGSIb3DQEBAQUAA4IBjwAwggGKAoIBgQDmZA3CfujmdgGIN2tI
            AqewZo1QnoPvCzAt8KOc/tywNakmHXwDLlwFgHjs7dL1xMPCnyW7Cfs5AeA6e32Z
            uy6QG14+fWUWp8jH4p8mDOqrthZo7JALDixFUg0NSxiktnnOINi7bqarOiu2mif3
            XqzuyUX5oI/Zygg6NO5cqEyhJFZoIckmEzljFRPgLBE9WWqAyNyVhe2IZt1ZTqT4
            PvIZlkBRJu9UUkoLZg/bFxtgHI1FrRKXht4oID/9Pr0ttn44vG+MxJb2jEC87DGR
            ZDK3H029MC8fRYL2/ux0pFYeuAkuHVu0Zh94LaWUtlqGtkpyksiY6NdNHTlgKuB6
            2aBEa2A6BV0RkjOlB2sdJ1aJ+8Bn3l3LAKgUXmSd2g/FNt4sUm4xp+FbexLHuDS+
            nA1EnuiA80Qesddy5rc3+USOLlwNDdek1UzWpwr9Nu/PNdfzO9FY4+X96cRrHl8r
            e26Y9LJtRS24mkgop9NMqEpJ9n/jce/m7ui4AASWVOqZHO0CAwEAAaNCMEAwDwYD
            VR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMCAQYwHQYDVR0OBBYEFFRY82utIPHR
            0THnpKj0hWI/bT/7MA0GCSqGSIb3DQEBCwUAA4IBgQAJKFvIkaYCzcx2q9J0RXel
            STBxTW3af+aM389OKfWeOR1o1lopswwAkg9DKvfRWCir9zW2X1f+QCVf1O1Gs7Vd
            NZzaqYBZ4oIzUwEkvMP4ZLqrM595jmu00hS9fEjojL+Ux5Ehlvrcdu9X7HN7y9sk
            mhXBkduH5jw+b+cV1pMIVbzkiwthOKOXazV6m1dUoZMBFp824tuYxJhvO4A8Rbx7
            RxYdZk0FTU6Q4EFIyMniHH+zEpOghI5aVkRA7tmAxlkzvzBZsvQgqsjyOV8sfPma
            Sem9qNk+sC7mxrAT13qqpFdQ3OxvXo7HSr79imY1F/3CzicIn6Atv96ymXchcvaG
            xCErkjuTHL9ySY7n+k7S2z7JHloJeqadJbmA/Oz4hGbtGJnRtXErm2t82u3Bt/UU
            ZgaMjeTLmdldGg8cN+iUZcoDG6D6/SKQzsO0ORwIsRkNtTFm2kvwygcdM9Rqb6Fl
            JP9aTVgvynNDW6NzS3hWDDgmmhk7vpJuEHDqIP6YBPU=
            """, options: .ignoreUnknownCharacters) ?? Data(),
        ),
    ]
}
