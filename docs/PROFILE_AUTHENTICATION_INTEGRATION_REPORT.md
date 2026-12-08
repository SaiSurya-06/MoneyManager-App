# Gate 1C-C authentication integration

`UuidProfilePinAuthenticator` stores a separate PBKDF2-SHA256 credential for each UUID in secure storage (100,000 iterations). It supports enrollment, verification, five-attempt lockout, credential change and an active credential pointer. `RoutedProfilePinAuthenticator` keeps legacy verification on the existing verifier and directs UUID profiles to the new one. Synthetic tests cover destination PIN requirements, lockout, rekey failure and biometric revocation.

The internal test shell exercises PIN and same-profile biometric unlock. It is not connected to the ordinary production route. Physical Android secure-storage and biometric UAT is still required before activation.
