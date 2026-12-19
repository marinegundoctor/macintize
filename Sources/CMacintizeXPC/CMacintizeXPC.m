#import "CMacintizeXPC.h"
#import <string.h>

bool MacintizeGetXPCAuditToken(NSXPCConnection *connection, audit_token_t *outToken) {
    if (connection == nil || outToken == NULL) {
        return false;
    }

    SEL selector = NSSelectorFromString(@"auditToken");
    if (![connection respondsToSelector:selector]) {
        return false;
    }

    NSMethodSignature *signature = [connection methodSignatureForSelector:selector];
    if (signature == nil || signature.methodReturnLength != sizeof(audit_token_t)) {
        return false;
    }

    audit_token_t token;
    memset(&token, 0, sizeof(token));

    NSInvocation *invocation = [NSInvocation invocationWithMethodSignature:signature];
    [invocation setSelector:selector];
    [invocation setTarget:connection];
    [invocation invoke];
    [invocation getReturnValue:&token];

    *outToken = token;
    return true;
}
