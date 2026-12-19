#ifndef CMacintizeXPC_h
#define CMacintizeXPC_h

#import <Foundation/Foundation.h>
#import <mach/message.h>
#import <stdbool.h>

NS_ASSUME_NONNULL_BEGIN

/// Extracts the kernel-verified audit_token_t from an NSXPCConnection.
/// Returns false (fail-closed) if the connection does not expose an auditToken.
bool MacintizeGetXPCAuditToken(NSXPCConnection *connection, audit_token_t *outToken);

NS_ASSUME_NONNULL_END

#endif /* CMacintizeXPC_h */
