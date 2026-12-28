import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

public enum AIAdvisorProvider: String, Codable, CaseIterable, Identifiable, Sendable {
    case appleIntelligence
    case gemini
    case openai
    case anthropic
    case perplexity
    case openrouter
    case groq
    case together
    case mistral
    case deepinfra
    case localOpenAI
    case customOpenAI

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .appleIntelligence: return "Apple Intelligence (On-Device)"
        case .gemini: return "Google Gemini"
        case .openai: return "OpenAI (ChatGPT)"
        case .anthropic: return "Anthropic (Claude)"
        case .perplexity: return "Perplexity (Orchestrator API)"
        case .openrouter: return "OpenRouter"
        case .groq: return "Groq"
        case .together: return "Together AI"
        case .mistral: return "Mistral AI"
        case .deepinfra: return "DeepInfra"
        case .localOpenAI: return "Local Server (Ollama / LM Studio / MLX)"
        case .customOpenAI: return "Custom OpenAI-Compatible"
        }
    }

    public var shortName: String {
        switch self {
        case .appleIntelligence: return "Apple Intelligence"
        case .gemini: return "Gemini"
        case .openai: return "OpenAI"
        case .anthropic: return "Claude"
        case .perplexity: return "Perplexity"
        case .openrouter: return "OpenRouter"
        case .groq: return "Groq"
        case .together: return "Together AI"
        case .mistral: return "Mistral"
        case .deepinfra: return "DeepInfra"
        case .localOpenAI: return "Local Server"
        case .customOpenAI: return "Custom API"
        }
    }

    public var requiresAPIKey: Bool {
        switch self {
        case .appleIntelligence, .localOpenAI:
            return false
        case .gemini, .openai, .anthropic, .perplexity, .openrouter, .groq, .together, .mistral, .deepinfra, .customOpenAI:
            return true
        }
    }

    public var usesNetwork: Bool {
        self != .appleIntelligence
    }

    public var supportsCustomEndpoint: Bool {
        self == .localOpenAI || self == .customOpenAI
    }

    public var defaultModel: String {
        switch self {
        case .appleIntelligence: return "SystemLanguageModel (On-Device)"
        case .gemini: return "gemini-3.5-flash-lite"
        case .openai: return "gpt-6-luna"
        case .anthropic: return "claude-haiku-5-5"
        case .perplexity: return "perplexity/auto"
        case .openrouter: return "google/gemini-3.5-flash-lite"
        case .groq: return "qwen/qwen3.8-27b"
        case .together: return "deepseek-ai/DeepSeek-V4.1-Flash"
        case .mistral: return "mistral-small-latest"
        case .deepinfra: return "deepseek-ai/DeepSeek-V4.1-Flash-1214"
        case .localOpenAI: return "qwen3.6:35b-a3b"
        case .customOpenAI: return "openrouter/free"
        }
    }

    public var suggestedModels: [String] {
        switch self {
        case .appleIntelligence:
            return []
        case .gemini:
            return [
                "gemini-3.5-flash-lite",
                "gemini-3.5-flash",
                "gemini-3.8-flash",
                "gemini-flash-lite-latest",
                "gemini-flash-latest",
                "gemma-4-31b-it"
            ]
        case .openai:
            return [
                "gpt-6-luna",
                "gpt-6.1-terra",
                "gpt-6.2-sol"
            ]
        case .anthropic:
            return [
                "claude-haiku-5-5",
                "claude-sonnet-5-6"
            ]
        case .perplexity:
            return [
                "perplexity/auto",
                "perplexity/glm-5.3",
                "perplexity/sonar"
            ]
        case .openrouter:
            return [
                "openrouter/free",
                "google/gemini-3.5-flash-lite",
                "google/gemini-3.8-flash",
                "deepseek/deepseek-v4.1",
                "anthropic/claude-haiku-5-5",
                "openai/gpt-6-luna"
            ]
        case .groq:
            return [
                "qwen/qwen3.8-27b",
                "openai/gpt-oss-20b"
            ]
        case .together:
            return [
                "deepseek-ai/DeepSeek-V4.1-Flash",
                "Qwen/Qwen3.5-9B",
                "Qwen/Qwen3.8-27B",
                "zai-org/GLM-5.3-Flash"
            ]
        case .mistral:
            return [
                "mistral-small-latest",
                "ministral-8b-latest",
                "mistral-medium-latest"
            ]
        case .deepinfra:
            return [
                "deepseek-ai/DeepSeek-V4.1-Flash-1214",
                "google/gemma-4-26B-A4B-it",
                "google/gemma-4-31B-it",
                "Qwen/Qwen4-35B-A3B",
                "meta-llama/Llama-4-Scout-17B-16E-Instruct"
            ]
        case .localOpenAI:
            return [
                "qwen3.6:35b-a3b",
                "qwen3.8:27b",
                "qwen3:8b",
                "mlx-community/Qwen3.6-35B-A3B-4bit"
            ]
        case .customOpenAI:
            return [
                "openrouter/free",
                "google/gemini-3.5-flash-lite",
                "deepseek/deepseek-v4.1"
            ]
        }
    }

    public var defaultEndpoint: String {
        switch self {
        case .appleIntelligence:
            return ""
        case .gemini:
            return "https://generativelanguage.googleapis.com/v1beta"
        case .openai:
            return "https://api.openai.com/v1/chat/completions"
        case .anthropic:
            return "https://api.anthropic.com/v1/messages"
        case .perplexity:
            return "https://api.perplexity.ai/orchestrator/v1/chat/completions"
        case .openrouter:
            return "https://openrouter.ai/api/v1/chat/completions"
        case .groq:
            return "https://api.groq.com/openai/v1/chat/completions"
        case .together:
            return "https://api.together.xyz/v1/chat/completions"
        case .mistral:
            return "https://api.mistral.ai/v1/chat/completions"
        case .deepinfra:
            return "https://api.deepinfra.com/v1/openai/chat/completions"
        case .localOpenAI:
            return "http://127.0.0.1:11434/v1/chat/completions"
        case .customOpenAI:
            return "https://openrouter.ai/api/v1/chat/completions"
        }
    }

    public var apiKeyPortalURL: URL? {
        switch self {
        case .gemini: return URL(string: "https://aistudio.google.com/apikey")
        case .openai: return URL(string: "https://platform.openai.com/api-keys")
        case .anthropic: return URL(string: "https://console.anthropic.com/settings/keys")
        case .perplexity: return URL(string: "https://www.perplexity.ai/settings/api")
        case .openrouter: return URL(string: "https://openrouter.ai/settings/keys")
        case .groq: return URL(string: "https://console.groq.com/keys")
        case .together: return URL(string: "https://api.together.ai/settings/api-keys")
        case .mistral: return URL(string: "https://console.mistral.ai/api-keys")
        case .deepinfra: return URL(string: "https://deepinfra.com/dash/api_keys")
        case .appleIntelligence, .localOpenAI, .customOpenAI:
            return nil
        }
    }

    public var apiKeyPortalHost: String? {
        switch self {
        case .gemini: return "aistudio.google.com/apikey"
        case .openai: return "platform.openai.com/api-keys"
        case .anthropic: return "console.anthropic.com/settings/keys"
        case .perplexity: return "perplexity.ai/settings/api"
        case .openrouter: return "openrouter.ai/settings/keys"
        case .groq: return "console.groq.com/keys"
        case .together: return "api.together.ai/settings/api-keys"
        case .mistral: return "console.mistral.ai/api-keys"
        case .deepinfra: return "deepinfra.com/dash/api_keys"
        case .appleIntelligence, .localOpenAI, .customOpenAI:
            return nil
        }
    }

    public var apiKeyHelpNote: String? {
        switch self {
        case .appleIntelligence:
            return "Runs 100% locally via Apple's FoundationModels framework. No API key or internet connection required."
        case .gemini:
            return "Sent securely via the x-goog-api-key header (never in the URL). Click Fetch Models to see every model enabled for your key."
        case .openai:
            return "Uses GPT-6 Chat Completions with max_completion_tokens."
        case .anthropic:
            return "Sent securely via the x-api-key header."
        case .perplexity:
            return "Uses Perplexity's Orchestrator API (separate API key from web Pro chat)."
        case .openrouter:
            return "Unified gateway for hundreds of models; use openrouter/free or append :free for free-tier options."
        case .groq:
            return "Ultra-fast LPU inference for open-weight models."
        case .together:
            return "Serverless open-weight inference including DeepSeek, Qwen, and GLM."
        case .mistral:
            return "Native Mistral AI API; -latest aliases track the newest release in each tier."
        case .deepinfra:
            return "Low-cost OpenAI-compatible inference for DeepSeek, Qwen, and Nemotron models."
        case .localOpenAI:
            return "Connects to localhost only (Ollama, LM Studio, or MLX server). No API key needed."
        case .customOpenAI:
            return "Any HTTPS OpenAI-compatible chat completions endpoint (or loopback HTTP for local servers)."
        }
    }
}

public enum AppleIntelligenceStatus: Sendable, Equatable {
    case available
    case unavailable(reason: String)

    public var isAvailable: Bool {
        if case .available = self { return true }
        return false
    }
}

public enum AIAdvisorSubjectKind: String, Codable, Sendable {
    case developerCache = "Developer Cache"
    case developerCacheSubfolder = "Developer Cache Subfolder"
    case diskSpaceItem = "Disk Space Item"
    case orphanItem = "Orphaned Library Item"
    case launchService = "Launch Agent / Daemon"
    case installerReceipt = "Installer Receipt (.pkg)"
    case relatedAppArtifact = "Application Support / Related File"
}

public struct AIAdvisorItemContext: Codable, Sendable, Equatable, Identifiable {
    public var id: String { "\(kind.rawValue):\(redactedPath):\(sizeDescription)" }
    public let kind: AIAdvisorSubjectKind
    public let displayName: String
    public let redactedPath: String
    public let sizeDescription: String
    public let isDirectory: Bool
    public let ownerOrToolHint: String?
    public let modifiedDescription: String?
    public let sampleChildren: [String]

    public init(
        kind: AIAdvisorSubjectKind,
        displayName: String,
        redactedPath: String,
        sizeDescription: String,
        isDirectory: Bool,
        ownerOrToolHint: String? = nil,
        modifiedDescription: String? = nil,
        sampleChildren: [String] = []
    ) {
        self.kind = kind
        self.displayName = displayName
        self.redactedPath = redactedPath
        self.sizeDescription = sizeDescription
        self.isDirectory = isDirectory
        self.ownerOrToolHint = ownerOrToolHint
        self.modifiedDescription = modifiedDescription
        self.sampleChildren = sampleChildren
    }

    /// Builds a PII-redacted, metadata-only context. Never reads file contents.
    public static func build(
        kind: AIAdvisorSubjectKind,
        displayName: String,
        url: URL,
        sizeBytes: Int64,
        isDirectory: Bool,
        ownerOrToolHint: String? = nil,
        modifiedAt: Date? = nil,
        sampleChildrenOverride: [String]? = nil,
        homeDirectory: URL = SystemPaths.homeDirectory,
        userName: String = NSUserName(),
        fullUserName: String = NSFullUserName()
    ) -> AIAdvisorItemContext {
        let rawChildren: [String]
        if let sampleChildrenOverride {
            rawChildren = sampleChildrenOverride
        } else if isDirectory {
            rawChildren = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
        } else {
            rawChildren = []
        }

        let cleanedChildren = rawChildren
            .filter { $0 != ".DS_Store" && !$0.isEmpty }
            .prefix(12)
            .map { name -> String in
                let redacted = AIAdvisorEngine.redactPII(
                    in: name,
                    homeDirectory: homeDirectory,
                    userName: userName,
                    fullUserName: fullUserName
                )
                return redacted.count > 60 ? String(redacted.prefix(57)) + "..." : redacted
            }

        let modifiedText: String? = modifiedAt.map {
            let fmt = ISO8601DateFormatter()
            fmt.formatOptions = [.withFullDate]
            return fmt.string(from: $0)
        }

        return AIAdvisorItemContext(
            kind: kind,
            displayName: AIAdvisorEngine.redactPII(
                in: displayName,
                homeDirectory: homeDirectory,
                userName: userName,
                fullUserName: fullUserName
            ),
            redactedPath: AIAdvisorEngine.redactPII(
                in: url.path,
                homeDirectory: homeDirectory,
                userName: userName,
                fullUserName: fullUserName
            ),
            sizeDescription: Formatting.byteString(max(0, sizeBytes)),
            isDirectory: isDirectory,
            ownerOrToolHint: ownerOrToolHint.map {
                AIAdvisorEngine.redactPII(
                    in: $0,
                    homeDirectory: homeDirectory,
                    userName: userName,
                    fullUserName: fullUserName
                )
            },
            modifiedDescription: modifiedText,
            sampleChildren: cleanedChildren
        )
    }
}

public struct AIAdvisorConfiguration: Codable, Sendable, Equatable {
    public let provider: AIAdvisorProvider
    public let model: String
    public let endpointURLString: String

    public init(
        provider: AIAdvisorProvider,
        model: String? = nil,
        endpointURLString: String? = nil
    ) {
        self.provider = provider
        let trimmedModel = model?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.model = trimmedModel.isEmpty ? provider.defaultModel : trimmedModel
        let trimmedEndpoint = endpointURLString?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        self.endpointURLString = trimmedEndpoint.isEmpty
            ? provider.defaultEndpoint
            : AIAdvisorEngine.migratedEndpointIfRetired(trimmedEndpoint, for: provider)
    }
}

public enum AIModelCostTier: Int, Codable, Sendable, Equatable, Comparable {
    case free = 0
    case tier1 = 1
    case tier2 = 2
    case tier3 = 3
    case tier4 = 4
    case tier5 = 5

    public static func < (lhs: AIModelCostTier, rhs: AIModelCostTier) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public var badge: String {
        switch self {
        case .free: return "Free"
        case .tier1: return "$"
        case .tier2: return "$$"
        case .tier3: return "$$$"
        case .tier4: return "$$$$"
        case .tier5: return "$$$$$"
        }
    }

    /// Maps blended USD per 1M tokens into a simple Free / $ – $$$$$ tier.
    public static func fromBlendedPerMillionUSD(_ usd: Double) -> AIModelCostTier {
        if usd <= 0.0001 { return .free }
        if usd <= 0.25 { return .tier1 }
        if usd <= 0.75 { return .tier2 }
        if usd <= 2.50 { return .tier3 }
        if usd <= 7.50 { return .tier4 }
        return .tier5
    }
}

public struct CuratedAIModelList: Sendable, Equatable {
    public let recommended: [String]
    public let otherTextModels: [String]
    public let rawFetchedCount: Int
    public let usedAppleIntelligence: Bool
    public let costTiers: [String: AIModelCostTier]

    public init(
        recommended: [String],
        otherTextModels: [String],
        rawFetchedCount: Int,
        usedAppleIntelligence: Bool,
        costTiers: [String: AIModelCostTier] = [:]
    ) {
        self.recommended = recommended
        self.otherTextModels = otherTextModels
        self.rawFetchedCount = rawFetchedCount
        self.usedAppleIntelligence = usedAppleIntelligence
        self.costTiers = costTiers
    }

    public var totalKeptCount: Int {
        recommended.count + otherTextModels.count
    }

    public func costTier(for modelID: String, provider: AIAdvisorProvider) -> AIModelCostTier {
        AIAdvisorEngine.estimatedCostTier(for: modelID, provider: provider, liveCostTiers: costTiers)
    }
}

public struct AIAdvisorResponse: Codable, Sendable, Equatable {
    public let providerName: String
    public let modelName: String
    public let analysisMarkdown: String
    public let promptSent: String
    public let generatedAt: Date

    public init(
        providerName: String,
        modelName: String,
        analysisMarkdown: String,
        promptSent: String,
        generatedAt: Date = Date()
    ) {
        self.providerName = providerName
        self.modelName = modelName
        self.analysisMarkdown = analysisMarkdown
        self.promptSent = promptSent
        self.generatedAt = generatedAt
    }
}

public enum AIAdvisorError: LocalizedError, Sendable {
    case missingAPIKey(AIAdvisorProvider)
    case appleIntelligenceUnavailable(String)
    case insecureEndpoint(String)
    case invalidEndpoint(String)
    case httpStatus(Int, String)
    case emptyResponse
    case malformedResponse(String)

    public var errorDescription: String? {
        switch self {
        case let .missingAPIKey(provider):
            return "No API key is saved in Keychain for \(provider.displayName)."
        case let .appleIntelligenceUnavailable(reason):
            return reason
        case let .insecureEndpoint(raw):
            return "Refusing insecure HTTP endpoint '\(raw)'. Only HTTPS endpoints (or http://localhost / 127.0.0.1 / ::1) are permitted."
        case let .invalidEndpoint(raw):
            return "Invalid endpoint URL: '\(raw)'."
        case let .httpStatus(code, detail):
            let suffix = detail.isEmpty ? "" : "\n\nProvider detail: \(detail)"
            switch code {
            case 401, 403:
                return "Authentication Failed (HTTP \(code)) — check your API key or account permissions in Settings → AI Advisor.\(suffix)"
            case 404:
                return "Model Not Found (HTTP 404) — this model ID may be retired or unavailable on your account. Open Settings → AI Advisor and click Fetch Models.\(suffix)"
            case 429:
                return "Rate Limit or Quota Exceeded (HTTP 429) — too many requests or free-tier quota reached. Wait a moment or retry with your fallback provider.\(suffix)"
            case 500:
                return "Provider Server Error (HTTP 500) — the AI provider hit an internal error. Try again or use your fallback provider.\(suffix)"
            case 502, 504:
                return "Temporary Gateway Timeout (HTTP \(code)) — the AI provider took too long to respond. Retry or use your fallback provider.\(suffix)"
            case 503:
                return "Service Unavailable (HTTP 503) — this model is temporarily overloaded or experiencing high demand. Try again shortly or retry with your fallback provider.\(suffix)"
            default:
                return detail.isEmpty ? "Provider returned HTTP \(code)." : "Provider returned HTTP \(code): \(detail)"
            }
        case .emptyResponse:
            return "The AI provider returned an empty response."
        case let .malformedResponse(reason):
            return "Could not parse AI provider response: \(reason)"
        }
    }
}

/// Strictly opt-in, on-demand, read-only, metadata-only AI Advisor.
/// Supports Apple's on-device FoundationModels plus Gemini, OpenAI, Claude, Perplexity,
/// OpenRouter, Groq, Together AI, Mistral, DeepInfra, and local/custom OpenAI-compatible servers.
public enum AIAdvisorEngine {
    public static let systemInstructions = """
    You are a helpful macOS storage reference assistant inside macintize, a Mac maintenance app. Explain what the described macOS folder, cache, or configuration file is used for, and describe the practical effect of moving it to the Trash (such as whether an app rebuilds it automatically, re-downloads large files, or loses saved user data).
    Never label a shared macOS Library root or multi-app umbrella directory (such as ~/Library/Group Containers, ~/Library/Application Support, ~/Library/Containers, ~/Library/Preferences, ~/Library/Caches, or ~/Library) as `Safe to Trash`. For shared or multi-app folders, always recommend `Keep — Drill Down & Clean Selectively` and advise drilling into individual subfolders instead.
    Format your answer using three concise sections:
    **What It Is**
    **Impact of Removing**
    **Recommendation** (begin with one label: `Safe to Trash`, `Safe if Old / Unused`, `Keep — Drill Down & Clean Selectively`, `Keep — High Re-download Cost`, or `Keep — Caution`).
    """

    private static let sharedUmbrellaPaths: Set<String> = [
        "~",
        "~/library",
        "~/library/application support",
        "~/library/caches",
        "~/library/containers",
        "~/library/group containers",
        "~/library/preferences",
        "~/library/logs",
        "~/library/saved application state",
        "~/library/httpstorages",
        "~/library/webkit",
        "~/library/launchagents",
        "~/library/developer",
        "~/library/mail",
        "~/library/messages",
        "~/library/metadata",
        "~/library/biome",
        "~/library/daemon containers",
        "~/library/keychains",
        "~/library/cookies",
        "~/library/calendars",
        "~/library/contacts",
        "~/library/accounts",
        "~/library/assistant",
        "~/library/autosave information",
        "~/library/mobile documents",
        "~/library/cloudstorage",
        "~/documents",
        "~/desktop",
        "~/downloads",
        "~/pictures",
        "~/movies",
        "~/music",
        "/applications",
        "/library",
        "/library/application support",
        "/library/caches",
        "/library/launchagents",
        "/library/launchdaemons",
        "/library/privilegedhelpertools",
        "/system",
        "/usr",
        "/opt/homebrew"
    ]

    /// Returns true when the redacted path is a shared multi-app macOS umbrella directory
    /// that users should drill into selectively rather than trashing as a whole.
    public static func isSharedUmbrellaDirectory(redactedPath: String) -> Bool {
        var normalized = redactedPath.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while normalized.count > 1 && normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        return sharedUmbrellaPaths.contains(normalized)
    }

    /// Deterministic post-check ensuring small models can never contradict themselves by labeling
    /// a shared umbrella directory (like `~/Library/Group Containers`) as `Safe to Trash`.
    public static func enforceSafetyGuardrails(
        markdown: String,
        context: AIAdvisorItemContext
    ) -> String {
        guard isSharedUmbrellaDirectory(redactedPath: context.redactedPath) else {
            return markdown
        }

        let patterns = [
            #"(?i)`?Safe to Trash`?"#,
            #"(?i)`?Safe if Old / Unused`?"#
        ]
        var adjusted = markdown
        var replaced = false
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern),
               regex.firstMatch(in: adjusted, range: NSRange(adjusted.startIndex..<adjusted.endIndex, in: adjusted)) != nil {
                adjusted = regex.stringByReplacingMatches(
                    in: adjusted,
                    range: NSRange(adjusted.startIndex..<adjusted.endIndex, in: adjusted),
                    withTemplate: "Keep — Drill Down & Clean Selectively"
                )
                replaced = true
            }
        }

        if replaced || !adjusted.localizedCaseInsensitiveContains("drill") {
            adjusted += "\n\n*Safety guidance: Do not remove this entire shared directory. Drill into it to inspect individual app subfolders and remove only specific leftovers or caches you recognize.*"
        }
        return adjusted
    }

    private static let retiredModelsByProvider: [AIAdvisorProvider: Set<String>] = [
        .gemini: ["gemini-2.5-flash", "gemini-2.5-pro", "gemini-2.5-flash-lite"],
        .openai: ["gpt-4o-mini", "gpt-4.1-mini", "gpt-4o", "o3-mini", "o4-mini"],
        .anthropic: ["claude-3-5-haiku-latest", "claude-sonnet-4-20250514"],
        .perplexity: ["sonar", "sonar-pro", "sonar-reasoning-pro"],
        .deepinfra: ["Qwen/Qwen3-32B"]
    ]

    public static func migratedModelIfRetired(_ storedModel: String, for provider: AIAdvisorProvider) -> String {
        let trimmed = storedModel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return provider.defaultModel }
        if let retired = retiredModelsByProvider[provider], retired.contains(trimmed) {
            return provider.defaultModel
        }
        return trimmed
    }

    public static func migratedEndpointIfRetired(_ storedEndpoint: String, for provider: AIAdvisorProvider) -> String {
        let trimmed = storedEndpoint.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return provider.defaultEndpoint }
        if provider == .perplexity && trimmed == "https://api.perplexity.ai/chat/completions" {
            return provider.defaultEndpoint
        }
        return trimmed
    }

    public static func appleIntelligenceStatus() -> AppleIntelligenceStatus {
        #if canImport(FoundationModels)
        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            return .available
        case .unavailable(.deviceNotEligible):
            return .unavailable(reason: "This Mac is not eligible for Apple Intelligence on-device models.")
        case .unavailable(.appleIntelligenceNotEnabled):
            return .unavailable(reason: "Enable Apple Intelligence in System Settings → Apple Intelligence & Siri to use the on-device advisor.")
        case .unavailable(.modelNotReady):
            return .unavailable(reason: "Apple Intelligence on-device model is still downloading or preparing. Try again shortly.")
        case let .unavailable(other):
            return .unavailable(reason: "Apple Intelligence is currently unavailable (\(other)).")
        @unknown default:
            return .unavailable(reason: "Apple Intelligence availability could not be determined.")
        }
        #else
        return .unavailable(reason: "FoundationModels is not available in this SDK build.")
        #endif
    }

    public static func redactPII(
        in text: String,
        homeDirectory: URL = SystemPaths.homeDirectory,
        userName: String = NSUserName(),
        fullUserName: String = NSFullUserName()
    ) -> String {
        var result = text

        let normalizedHome = PathSafetyPolicy.normalizePath(homeDirectory.path)
        if !normalizedHome.isEmpty && normalizedHome != "/" {
            result = result.replacingOccurrences(
                of: normalizedHome,
                with: "~",
                options: [.caseInsensitive]
            )
        }

        if let regex = try? NSRegularExpression(pattern: #"/Users/[^/\s"']+(?=/|$)"#, options: []) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = regex.stringByReplacingMatches(in: result, options: [], range: range, withTemplate: "~")
        }

        let trimmedFullName = fullUserName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedFullName.count >= 3 {
            result = result.replacingOccurrences(
                of: trimmedFullName,
                with: "<user>",
                options: [.caseInsensitive]
            )
        }

        let trimmedUser = userName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedUser.count >= 3 {
            result = result.replacingOccurrences(
                of: trimmedUser,
                with: "<user>",
                options: [.caseInsensitive]
            )
        }

        return result
    }

    /// Replaces high-entropy DerivedData suffixes (e.g. `macintize-bzclmaymlzvdlcfqinnsqfhwknad`)
    /// and long hexadecimal blob IDs with readable placeholders so Apple's on-device guardrail
    /// classifier doesn't falsely flag random hashes as suspicious/obfuscated content.
    public static func sanitizeOpaqueTokens(in text: String) -> String {
        var result = text

        if let derivedRegex = try? NSRegularExpression(pattern: #"-[a-z]{20,36}(?=/|$|\s|",|\))"#, options: []) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = derivedRegex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: "-<build-id>"
            )
        }

        if let hexRegex = try? NSRegularExpression(pattern: #"\b[0-9a-fA-F]{20,}\b"#, options: []) {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            result = hexRegex.stringByReplacingMatches(
                in: result,
                options: [],
                range: range,
                withTemplate: "<hex-hash>"
            )
        }

        return result
    }

    public static func validateEndpointURL(_ raw: String, allowLocalHTTP: Bool = true) throws -> URL {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            throw AIAdvisorError.invalidEndpoint(raw)
        }

        if scheme == "https" {
            return url
        }

        if scheme == "http" && allowLocalHTTP {
            let isLoopback = (host == "localhost" || host == "127.0.0.1" || host == "::1" || host == "[::1]")
            if isLoopback {
                return url
            }
            throw AIAdvisorError.insecureEndpoint(raw)
        }

        throw AIAdvisorError.insecureEndpoint(raw)
    }

    public static func stripThinkingBlocks(from text: String) -> String {
        var cleaned = text
        if let regex = try? NSRegularExpression(
            pattern: #"<think>[\s\S]*?</think>"#,
            options: [.caseInsensitive]
        ) {
            let range = NSRange(cleaned.startIndex..<cleaned.endIndex, in: cleaned)
            cleaned = regex.stringByReplacingMatches(in: cleaned, options: [], range: range, withTemplate: "")
        }
        return cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public static func buildPrompts(
        for context: AIAdvisorItemContext,
        provider: AIAdvisorProvider = .gemini
    ) -> (system: String, user: String) {
        if provider == .appleIntelligence {
            var lines: [String] = [
                "Item Summary:",
                "- Name: \(sanitizeOpaqueTokens(in: context.displayName))",
                "- Category: \(context.kind.rawValue)",
                "- Type: \(context.isDirectory ? "Directory" : "File")",
                "- Path: \(sanitizeOpaqueTokens(in: context.redactedPath))",
                "- Size: \(context.sizeDescription)"
            ]
            if let hint = context.ownerOrToolHint, !hint.isEmpty {
                lines.append("- Associated App/Tool: \(sanitizeOpaqueTokens(in: hint))")
            }
            if let modified = context.modifiedDescription, !modified.isEmpty {
                lines.append("- Last Modified: \(modified)")
            }
            if !context.sampleChildren.isEmpty {
                let sample = context.sampleChildren
                    .prefix(8)
                    .map { sanitizeOpaqueTokens(in: $0) }
                    .joined(separator: ", ")
                lines.append("- Example Subitems: \(sample)")
            }
            if isSharedUmbrellaDirectory(redactedPath: context.redactedPath) {
                lines.append("- Scope Note: Shared multi-app macOS directory. Do NOT recommend trashing the entire folder; advise drilling into individual subfolders selectively.")
            }
            let summary = lines.joined(separator: "\n")
            let capped = summary.count > 1_200 ? String(summary.prefix(1_200)) : summary
            return (system: systemInstructions, user: capped)
        }

        let sanitizedContext = AIAdvisorItemContext(
            kind: context.kind,
            displayName: sanitizeOpaqueTokens(in: context.displayName),
            redactedPath: context.redactedPath,
            sizeDescription: context.sizeDescription,
            isDirectory: context.isDirectory,
            ownerOrToolHint: context.ownerOrToolHint,
            modifiedDescription: context.modifiedDescription,
            sampleChildren: context.sampleChildren.map { sanitizeOpaqueTokens(in: $0) }
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let payloadJSON = (try? encoder.encode(sanitizedContext)).flatMap { String(data: $0, encoding: .utf8) } ?? "{}"
        let cappedPayload = payloadJSON.count > 1_400 ? String(payloadJSON.prefix(1_400)) + "\n}" : payloadJSON
        return (system: systemInstructions, user: cappedPayload)
    }

    public static func analyze(
        context: AIAdvisorItemContext,
        configuration: AIAdvisorConfiguration,
        apiKey: String?
    ) async throws -> AIAdvisorResponse {
        let prompts = buildPrompts(for: context, provider: configuration.provider)
        DiagnosticLogger.shared.info(
            category: "AIAdvisor",
            "Analyze '\(context.displayName)' via \(configuration.provider.shortName) (\(configuration.model))."
        )
        do {
            let maxTokens: Int
            switch configuration.provider {
            case .gemini: maxTokens = 4_096
            case .openai: maxTokens = 2_048
            default: maxTokens = 1_100
            }
            let rawReply = try await dispatch(
                system: prompts.system,
                user: prompts.user,
                configuration: configuration,
                apiKey: apiKey,
                maxOutputTokens: maxTokens
            )
            let cleaned = stripThinkingBlocks(from: rawReply)
            guard !cleaned.isEmpty else {
                throw AIAdvisorError.emptyResponse
            }
            let guarded = enforceSafetyGuardrails(markdown: cleaned, context: context)
            return AIAdvisorResponse(
                providerName: configuration.provider.shortName,
                modelName: configuration.model,
                analysisMarkdown: guarded,
                promptSent: prompts.user,
                generatedAt: Date()
            )
        } catch {
            DiagnosticLogger.shared.error(
                category: "AIAdvisor",
                "Analyze failed via \(configuration.provider.shortName) (\(configuration.model)): \(error.localizedDescription)",
                redactSecret: apiKey
            )
            throw error
        }
    }

    public static func testConnection(
        configuration: AIAdvisorConfiguration,
        apiKey: String?
    ) async throws -> String {
        DiagnosticLogger.shared.info(
            category: "AIAdvisor",
            "Testing connection to \(configuration.provider.shortName) (\(configuration.model))."
        )
        do {
            let maxTokens: Int
            switch configuration.provider {
            case .gemini: maxTokens = 512
            case .openai: maxTokens = 256
            default: maxTokens = 128
            }
            let reply = try await dispatch(
                system: "Reply with the exact word OK.",
                user: "Connection check.",
                configuration: configuration,
                apiKey: apiKey,
                maxOutputTokens: maxTokens
            )
            let cleaned = stripThinkingBlocks(from: reply)
            guard !cleaned.isEmpty else {
                throw AIAdvisorError.emptyResponse
            }
            DiagnosticLogger.shared.info(
                category: "AIAdvisor",
                "Connection succeeded for \(configuration.provider.shortName) (\(configuration.model))."
            )
            return "Connected to \(configuration.provider.shortName) (\(configuration.model))."
        } catch {
            DiagnosticLogger.shared.error(
                category: "AIAdvisor",
                "Connection test failed for \(configuration.provider.shortName) (\(configuration.model)): \(error.localizedDescription)",
                redactSecret: apiKey
            )
            throw error
        }
    }

    /// Zero-latency cost-tier estimator (Free, $, $$, $$$, $$$$, $$$$$).
    /// Uses live pricing when the provider's `/models` endpoint returned it, otherwise falls back
    /// to an accurate local model-family estimator.
    public static func estimatedCostTier(
        for modelID: String,
        provider: AIAdvisorProvider,
        liveCostTiers: [String: AIModelCostTier] = [:]
    ) -> AIModelCostTier {
        if let live = liveCostTiers[modelID] {
            return live
        }
        if provider == .appleIntelligence || provider == .localOpenAI {
            return .free
        }
        let lower = modelID.lowercased()
        if lower.hasSuffix(":free") || lower.contains("-free") || lower == "free" {
            return .free
        }

        // Tier 5 ($$$$$) — heavy frontier models
        let tier5Hints = ["opus", "ultra", "astra", "fable", "o1-", "/o1", "o3-", "/o3"]
        if tier5Hints.contains(where: { lower.contains($0) }) {
            return .tier5
        }

        // Tier 1 ($) — ultra-low-cost / lite / tiny / small open-weights & flash-lite
        let tier1Hints = [
            "flash-lite", "nano", "ministral", "mistral-small", "gpt-oss-20b",
            "llama-4-scout", "llama-3.1-8b", "llama-3.2-", "gemma-3-", "gemma-4-26b",
            "gemma-4-31b", "qwen-flash", "qwen3.8-flash", "qwen3.5-flash", "qwen3.6-",
            "qwen3.5-35b", "qwen4-35b", "deepseek-v4-flash", "deepseek-v4.1-flash",
            "deepseek-v3", "hy4-flash", "hy4.1-flash", "ling-", "glm-5.3-flash",
            "mimo-", "minimax-m", "gpt-6-mini", "gpt-5-mini", "gpt-4o-mini", "gpt-4.1-mini",
            "3b", "4b", "7b", "8b", "9b", "12b", "14b", "17b", "20b", "24b", "26b", "27b", "31b"
        ]
        if tier1Hints.contains(where: { lower.contains($0) }) {
            return .tier1
        }

        // Tier 2 ($$) — standard fast models (flash, haiku, luna, mid-size open)
        let tier2Hints = [
            "flash", "haiku", "luna", "mini", "small", "scout", "maverick",
            "llama-3.3-70b", "gpt-oss-120b", "sonar", "mistral-medium", "qwen", "deepseek", "auto"
        ]
        if tier2Hints.contains(where: { lower.contains($0) }) {
            return .tier2
        }

        // Tier 3 ($$$) — mid-high general models
        let tier3Hints = ["sonnet", "terra", "mistral-large", "codestral", "gpt-6", "gpt-5", "pro"]
        if tier3Hints.contains(where: { lower.contains($0) }) {
            return .tier3
        }

        // Tier 4 ($$$$) — reasoning / large flagship tiers
        let tier4Hints = ["max", "large", "r1", "reasoning", "thinking"]
        if tier4Hints.contains(where: { lower.contains($0) }) {
            return .tier4
        }

        return .tier2
    }

    private static func sortByCostTier(
        _ models: [String],
        provider: AIAdvisorProvider,
        liveCostTiers: [String: AIModelCostTier]
    ) -> [String] {
        models.enumerated()
            .sorted { lhs, rhs in
                let t0 = estimatedCostTier(for: lhs.element, provider: provider, liveCostTiers: liveCostTiers)
                let t1 = estimatedCostTier(for: rhs.element, provider: provider, liveCostTiers: liveCostTiers)
                if t0 != t1 { return t0 < t1 }
                return lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    /// Queries the active provider's live `/models` endpoint, removes non-text / image / video /
    /// audio / embedding / frontier-overkill models, assigns cost tiers, and (when available) uses
    /// on-device Apple Intelligence to rank the best fast, cost-effective models at the top.
    public static func fetchCuratedModels(
        configuration: AIAdvisorConfiguration,
        apiKey: String?
    ) async throws -> CuratedAIModelList {
        let fetched = try await fetchAvailableModelsWithPricing(configuration: configuration, apiKey: apiKey)
        guard configuration.provider != .appleIntelligence else {
            return CuratedAIModelList(
                recommended: fetched.models,
                otherTextModels: [],
                rawFetchedCount: fetched.models.count,
                usedAppleIntelligence: false,
                costTiers: fetched.liveCostTiers
            )
        }
        return await curateFetchedModels(
            fetched.models,
            for: configuration.provider,
            liveCostTiers: fetched.liveCostTiers
        )
    }

    /// Two-stage model curator:
    /// 1. Deterministic pre-filter removing image, video, audio, embedding, robotics, and frontier-overkill models.
    /// 2. Optional on-device Apple Intelligence ranking (strictly intersected with verified input IDs),
    ///    ordered cheapest cost tier first within each section.
    public static func curateFetchedModels(
        _ rawModels: [String],
        for provider: AIAdvisorProvider,
        liveCostTiers: [String: AIModelCostTier] = [:],
        allowOnDeviceRanking: Bool = true
    ) async -> CuratedAIModelList {
        let filtered = prefilterAdvisorTextModels(rawModels)
        let heuristic = heuristicPartition(filtered, for: provider)

        let resolvedTiers: [String: AIModelCostTier] = Dictionary(
            uniqueKeysWithValues: filtered.map { id in
                (id, estimatedCostTier(for: id, provider: provider, liveCostTiers: liveCostTiers))
            }
        )

        guard allowOnDeviceRanking,
              filtered.count > 2,
              appleIntelligenceStatus().isAvailable else {
            return CuratedAIModelList(
                recommended: sortByCostTier(heuristic.recommended, provider: provider, liveCostTiers: resolvedTiers),
                otherTextModels: sortByCostTier(heuristic.others, provider: provider, liveCostTiers: resolvedTiers),
                rawFetchedCount: rawModels.count,
                usedAppleIntelligence: false,
                costTiers: resolvedTiers
            )
        }

        if let aiRanked = await rankWithAppleIntelligence(candidates: filtered) {
            return CuratedAIModelList(
                recommended: sortByCostTier(aiRanked.recommended, provider: provider, liveCostTiers: resolvedTiers),
                otherTextModels: sortByCostTier(aiRanked.others, provider: provider, liveCostTiers: resolvedTiers),
                rawFetchedCount: rawModels.count,
                usedAppleIntelligence: true,
                costTiers: resolvedTiers
            )
        }

        return CuratedAIModelList(
            recommended: sortByCostTier(heuristic.recommended, provider: provider, liveCostTiers: resolvedTiers),
            otherTextModels: sortByCostTier(heuristic.others, provider: provider, liveCostTiers: resolvedTiers),
            rawFetchedCount: rawModels.count,
            usedAppleIntelligence: false,
            costTiers: resolvedTiers
        )
    }

    /// Deterministic filter stripping image, video, audio, music, embedding, robotics, and heavy frontier models.
    public static func prefilterAdvisorTextModels(_ rawModels: [String]) -> [String] {
        let blockedSubstrings = [
            // Image generation / editing / vision-only utilities
            "nano-banana", "-image", "imagen", "flux", "bria/", "seedream", "sdxl",
            "dall-e", "stable-diffusion", "blur_background", "remove_background",
            "erase_foreground", "fibo_edit", "/expand", "gpt-image", "chatgpt-image",
            "pixtral", "llava", "internvl", "molmo", "florence", "kosmos", "colpali",
            "clip-", "siglip", "controlnet", "upscale", "inpaint",
            // Video generation
            "veo-", "/veo", "ltx-", "seedance", "sora", "kling", "runway",
            // Audio / Music / Speech
            "lyria", "transcribe", "whisper", "distil-whisper", "tts", "kokoro",
            "orpheus", "voxtral", "realtime", "audio", "speech", "playai",
            "cartesia", "suno",
            // Embeddings / Rerankers / Guardrails / Moderation / Legacy completions / OCR / Robotics
            "embed", "sentence-transformers/", "minilm", "bge-", "e5-", "voyage-",
            "rerank", "moderation", "guard", "shieldgemma", "aqa", "babbage", "davinci",
            "robotics", "computer-use", "customtools", "ocr", "antigravity-preview", "allam",
            // Overkill frontier / huge / slow tiers unnecessary for a 3-bullet storage advisor
            "opus", "astra", "fable", "ultra", "deep-research", "480b", "397b", "405b",
            "muse-glimmer", "-pro-preview", "-pro-0", "-v4-pro", "gemini-4-neon",
            "gemini-4-carbon", "gemini-4-argon", "gemini-4-hydrogen", "gemini-4-helium",
            "gemini-helium", "gemini-pro-latest", "gemini-2.5-pro", "gemini-3.1-pro",
            "seed-2.0-pro", "seed-2.0-code"
        ]

        var seen = Set<String>()
        var kept: [String] = []
        for id in rawModels {
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { continue }
            let lower = trimmed.lowercased()
            if blockedSubstrings.contains(where: { lower.contains($0) }) {
                continue
            }
            kept.append(trimmed)
        }
        return kept
    }

    private static func heuristicPartition(
        _ candidates: [String],
        for provider: AIAdvisorProvider
    ) -> (recommended: [String], others: [String]) {
        let preferredHints = [
            "flash-lite", "flash", "haiku", "luna", "terra", "mini", "small",
            "ministral", "gemma-4", "qwen3.8", "qwen3.6", "qwen4", "qwen3.5",
            "llama-4-scout", "gpt-oss-20b", "free", "auto", "sonar"
        ]
        let presetSet = Set(provider.suggestedModels.map { $0.lowercased() })

        func score(_ id: String) -> Int {
            let lower = id.lowercased()
            var pts = 0
            if presetSet.contains(lower) { pts += 100 }
            if lower.contains("flash-lite") || lower.contains("haiku") || lower.contains("luna") || lower.contains("small") {
                pts += 40
            } else if lower.contains("flash") || lower.contains("mini") || lower.contains("scout") || lower.contains("20b") {
                pts += 30
            }
            if preferredHints.contains(where: { lower.contains($0) }) { pts += 15 }
            if lower.contains("preview") || lower.contains("exp") || lower.contains("legacy") || lower.contains("2.5") || lower.contains("3.1") {
                pts -= 12
            }
            return pts
        }

        let sorted = candidates.sorted { lhs, rhs in
            let s0 = score(lhs)
            let s1 = score(rhs)
            if s0 != s1 { return s0 > s1 }
            return lhs.localizedStandardCompare(rhs) == .orderedDescending
        }

        let recCount = min(6, sorted.count)
        let recommended = Array(sorted.prefix(recCount))
        let others = Array(sorted.dropFirst(recCount).prefix(24))
        return (recommended, others)
    }

    private static func rankWithAppleIntelligence(
        candidates: [String]
    ) async -> (recommended: [String], others: [String])? {
        #if canImport(FoundationModels)
        let capped = Array(candidates.prefix(40))
        let candidateSet = Set(capped)

        let instructions = """
        You curate a dropdown of AI models for a lightweight macOS disk storage advisor that writes short 3-section explanations.
        From the provided model IDs, pick up to 5 fast, affordable, modern general-purpose text models for RECOMMENDED, and list other suitable general text models under OTHER. Omit any image, video, audio, embedding, or overly expensive frontier models.
        Reply ONLY in this exact format using verbatim IDs from the list:
        RECOMMENDED:
        id1
        id2
        OTHER:
        id3
        id4
        """
        let prompt = "Available model IDs:\n" + capped.joined(separator: "\n")

        do {
            let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            let session = LanguageModelSession(model: model, instructions: instructions)
            let response = try await session.respond(to: prompt)
            let text = response.content

            var rec: [String] = []
            var other: [String] = []
            var inRecommended = false
            var inOther = false
            var seen = Set<String>()

            for rawLine in text.components(separatedBy: .newlines) {
                let line = rawLine
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .trimmingCharacters(in: CharacterSet(charactersIn: "-*•` "))
                let upper = line.uppercased()
                if upper.hasPrefix("RECOMMENDED") {
                    inRecommended = true
                    inOther = false
                    continue
                }
                if upper.hasPrefix("OTHER") {
                    inRecommended = false
                    inOther = true
                    continue
                }
                guard candidateSet.contains(line), seen.insert(line).inserted else { continue }
                if inRecommended && rec.count < 6 {
                    rec.append(line)
                } else if inOther && other.count < 24 {
                    other.append(line)
                }
            }

            guard !rec.isEmpty else { return nil }
            // Append any remaining valid candidates not already placed (up to 24 in OTHER)
            for id in capped where !seen.contains(id) && other.count < 24 {
                other.append(id)
            }
            return (rec, other)
        } catch {
            DiagnosticLogger.shared.debug(
                category: "AIAdvisor",
                "On-device model curation skipped: \(error.localizedDescription)"
            )
            return nil
        }
        #else
        return nil
        #endif
    }

    public static func fetchAvailableModels(
        configuration: AIAdvisorConfiguration,
        apiKey: String?
    ) async throws -> [String] {
        try await fetchAvailableModelsWithPricing(configuration: configuration, apiKey: apiKey).models
    }

    private static func fetchAvailableModelsWithPricing(
        configuration: AIAdvisorConfiguration,
        apiKey: String?
    ) async throws -> (models: [String], liveCostTiers: [String: AIModelCostTier]) {
        let provider = configuration.provider
        if provider == .appleIntelligence {
            return ([provider.defaultModel], [provider.defaultModel: .free])
        }

        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if provider.requiresAPIKey && trimmedKey.isEmpty {
            throw AIAdvisorError.missingAPIKey(provider)
        }

        DiagnosticLogger.shared.info(
            category: "AIAdvisor",
            "Fetching live model list from \(provider.shortName)."
        )

        do {
            let result: (models: [String], liveCostTiers: [String: AIModelCostTier])
            switch provider {
            case .appleIntelligence:
                result = ([provider.defaultModel], [provider.defaultModel: .free])
            case .gemini:
                result = (try await fetchGeminiModels(apiKey: trimmedKey), [:])
            case .anthropic:
                result = (try await fetchAnthropicModels(apiKey: trimmedKey), [:])
            case .openai, .perplexity, .openrouter, .groq, .together, .mistral, .deepinfra, .localOpenAI, .customOpenAI:
                let listEndpoint = try deriveModelsEndpoint(from: configuration.endpointURLString)
                result = try await fetchOpenAIModelsWithPricing(
                    endpoint: listEndpoint,
                    apiKey: trimmedKey.isEmpty ? nil : trimmedKey
                )
            }
            DiagnosticLogger.shared.info(
                category: "AIAdvisor",
                "Fetched \(result.models.count) model(s) from \(provider.shortName) (\(result.liveCostTiers.count) with live pricing)."
            )
            return result
        } catch {
            DiagnosticLogger.shared.error(
                category: "AIAdvisor",
                "Failed to fetch models from \(provider.shortName): \(error.localizedDescription)",
                redactSecret: apiKey
            )
            throw error
        }
    }

    private static func deriveModelsEndpoint(from chatCompletionsURL: String) throws -> URL {
        let trimmed = chatCompletionsURL.trimmingCharacters(in: .whitespacesAndNewlines)
        let candidate: String
        if let range = trimmed.range(of: "/chat/completions") {
            candidate = String(trimmed[..<range.lowerBound]) + "/models"
        } else if trimmed.hasSuffix("/models") {
            candidate = trimmed
        } else {
            candidate = trimmed.trimmingCharacters(in: CharacterSet(charactersIn: "/")) + "/models"
        }
        return try validateEndpointURL(candidate, allowLocalHTTP: true)
    }

    private static func fetchGeminiModels(apiKey: String) async throws -> [String] {
        let url = try validateEndpointURL("https://generativelanguage.googleapis.com/v1beta/models", allowLocalHTTP: false)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        let data = try await sendRequest(request, redactSecret: apiKey)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["models"] as? [[String: Any]] else {
            throw AIAdvisorError.malformedResponse("Missing Gemini models array.")
        }

        let ids: [String] = list.compactMap { entry in
            guard let name = entry["name"] as? String else { return nil }
            if let methods = entry["supportedGenerationMethods"] as? [String],
               !methods.contains("generateContent") {
                return nil
            }
            let stripped = name.hasPrefix("models/") ? String(name.dropFirst("models/".count)) : name
            return stripped
        }
        return Array(Set(ids)).sorted { $0.localizedStandardCompare($1) == .orderedDescending }
    }

    private static func fetchAnthropicModels(apiKey: String) async throws -> [String] {
        let url = try validateEndpointURL("https://api.anthropic.com/v1/models", allowLocalHTTP: false)
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let data = try await sendRequest(request, redactSecret: apiKey)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let list = root["data"] as? [[String: Any]] else {
            throw AIAdvisorError.malformedResponse("Missing Anthropic data array.")
        }
        return Array(Set(list.compactMap { $0["id"] as? String }))
            .sorted { $0.localizedStandardCompare($1) == .orderedDescending }
            .prefix(80)
            .map { $0 }
    }

    private static func fetchOpenAIModelsWithPricing(
        endpoint: URL,
        apiKey: String?
    ) async throws -> (models: [String], liveCostTiers: [String: AIModelCostTier]) {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "GET"
        request.timeoutInterval = 20
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        let data = try await sendRequest(request, redactSecret: apiKey)
        let json = try JSONSerialization.jsonObject(with: data)
        let entries: [[String: Any]]
        if let obj = json as? [String: Any], let arr = obj["data"] as? [[String: Any]] {
            entries = arr
        } else if let obj = json as? [String: Any], let arr = obj["models"] as? [[String: Any]] {
            entries = arr
        } else if let arr = json as? [[String: Any]] {
            entries = arr
        } else {
            throw AIAdvisorError.malformedResponse("Unrecognized /models JSON shape.")
        }

        var ids: [String] = []
        var liveTiers: [String: AIModelCostTier] = [:]
        for entry in entries {
            guard let id = entry["id"] as? String else { continue }
            ids.append(id)
            if let pricing = entry["pricing"] as? [String: Any],
               let blendedUSDPerMillion = parseBlendedPerMillionUSD(from: pricing) {
                liveTiers[id] = AIModelCostTier.fromBlendedPerMillionUSD(blendedUSDPerMillion)
            }
        }
        let uniqueSorted = Array(Set(ids))
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return (uniqueSorted, liveTiers)
    }

    private static func parseNumericValue(_ raw: Any?) -> Double? {
        if let num = raw as? Double { return num }
        if let num = raw as? Int { return Double(num) }
        if let str = raw as? String { return Double(str.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    /// Parses live per-token or per-million-token pricing from OpenRouter, Together AI, or DeepInfra
    /// `/models` JSON objects without requiring any extra HTTP requests.
    private static func parseBlendedPerMillionUSD(from pricing: [String: Any]) -> Double? {
        // OpenRouter: `prompt` & `completion` in USD per token (strings or numbers)
        if let prompt = parseNumericValue(pricing["prompt"]),
           let completion = parseNumericValue(pricing["completion"]),
           prompt >= 0, completion >= 0 {
            let avg = (prompt + completion) / 2.0
            return avg < 0.01 ? avg * 1_000_000.0 : avg
        }
        // Together AI / OpenAI-compat extensions: `input` & `output` (typically USD per 1M tokens)
        if let input = parseNumericValue(pricing["input"]),
           let output = parseNumericValue(pricing["output"]),
           input >= 0, output >= 0 {
            let avg = (input + output) / 2.0
            return avg < 0.001 ? avg * 1_000_000.0 : avg
        }
        // DeepInfra: `cents_per_input_token` & `cents_per_output_token`
        if let centsIn = parseNumericValue(pricing["cents_per_input_token"]),
           let centsOut = parseNumericValue(pricing["cents_per_output_token"]),
           centsIn >= 0, centsOut >= 0 {
            let avgCentsPerToken = (centsIn + centsOut) / 2.0
            return (avgCentsPerToken / 100.0) * 1_000_000.0
        }
        return nil
    }

    private static func dispatch(
        system: String,
        user: String,
        configuration: AIAdvisorConfiguration,
        apiKey: String?,
        maxOutputTokens: Int
    ) async throws -> String {
        let trimmedKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if configuration.provider.requiresAPIKey && trimmedKey.isEmpty {
            throw AIAdvisorError.missingAPIKey(configuration.provider)
        }

        switch configuration.provider {
        case .appleIntelligence:
            return try await callAppleIntelligence(system: system, user: user)
        case .gemini:
            return try await callGemini(system: system, user: user, model: configuration.model, apiKey: trimmedKey, maxTokens: maxOutputTokens)
        case .anthropic:
            return try await callAnthropic(system: system, user: user, model: configuration.model, apiKey: trimmedKey, maxTokens: maxOutputTokens)
        case .openai, .perplexity, .openrouter, .groq, .together, .mistral, .deepinfra, .localOpenAI, .customOpenAI:
            let endpoint = try validateEndpointURL(configuration.endpointURLString, allowLocalHTTP: true)
            return try await callOpenAICompatible(
                provider: configuration.provider,
                endpoint: endpoint,
                system: system,
                user: user,
                model: configuration.model,
                apiKey: trimmedKey.isEmpty ? nil : trimmedKey,
                maxTokens: maxOutputTokens
            )
        }
    }

    private static func callAppleIntelligence(system: String, user: String) async throws -> String {
        #if canImport(FoundationModels)
        switch appleIntelligenceStatus() {
        case .available:
            let model = SystemLanguageModel(useCase: .general, guardrails: .permissiveContentTransformations)
            let session = LanguageModelSession(model: model, instructions: system)
            let response = try await session.respond(to: user)
            return response.content
        case let .unavailable(reason):
            throw AIAdvisorError.appleIntelligenceUnavailable(reason)
        }
        #else
        throw AIAdvisorError.appleIntelligenceUnavailable("FoundationModels is not available in this SDK build.")
        #endif
    }

    private static func callGemini(
        system: String,
        user: String,
        model: String,
        apiKey: String,
        maxTokens: Int
    ) async throws -> String {
        let allowed = CharacterSet.urlPathAllowed.subtracting(CharacterSet(charactersIn: "/?#"))
        let encodedModel = model.addingPercentEncoding(withAllowedCharacters: allowed) ?? model
        let rawURL = "https://generativelanguage.googleapis.com/v1beta/models/\(encodedModel):generateContent"
        let url = try validateEndpointURL(rawURL, allowLocalHTTP: false)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")

        // Gemini 3.5+ / 4 deprecates custom temperature; omit it for clean compatibility.
        let body: [String: Any] = [
            "systemInstruction": [
                "parts": [["text": system]]
            ],
            "contents": [
                [
                    "role": "user",
                    "parts": [["text": user]]
                ]
            ],
            "generationConfig": [
                "maxOutputTokens": maxTokens
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await sendRequest(request, redactSecret: apiKey)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = root["candidates"] as? [[String: Any]],
              let first = candidates.first,
              let content = first["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw AIAdvisorError.malformedResponse("Missing Gemini candidate text.")
        }

        // Exclude internal reasoning/thought parts when present on Gemini 3.5+/4 models.
        let visibleParts = parts.filter { ($0["thought"] as? Bool) != true }
        let candidateParts = visibleParts.isEmpty ? parts : visibleParts
        let joined = candidateParts.compactMap { $0["text"] as? String }.joined(separator: "\n")
        guard !joined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            if let reason = first["finishReason"] as? String, !reason.isEmpty {
                throw AIAdvisorError.malformedResponse("Gemini returned no visible text (finishReason: \(reason)). Try a faster Flash model or retry with your fallback provider.")
            }
            throw AIAdvisorError.emptyResponse
        }
        return joined
    }

    private static func callAnthropic(
        system: String,
        user: String,
        model: String,
        apiKey: String,
        maxTokens: Int
    ) async throws -> String {
        let url = try validateEndpointURL("https://api.anthropic.com/v1/messages", allowLocalHTTP: false)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 35
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": [
                ["role": "user", "content": user]
            ]
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await sendRequest(request, redactSecret: apiKey)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let blocks = root["content"] as? [[String: Any]] else {
            throw AIAdvisorError.malformedResponse("Missing Anthropic content blocks.")
        }

        let text = blocks
            .filter { ($0["type"] as? String) == "text" }
            .compactMap { $0["text"] as? String }
            .joined(separator: "\n")
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw AIAdvisorError.emptyResponse
        }
        return text
    }

    private static func callOpenAICompatible(
        provider: AIAdvisorProvider,
        endpoint: URL,
        system: String,
        user: String,
        model: String,
        apiKey: String?,
        maxTokens: Int
    ) async throws -> String {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 45
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let apiKey, !apiKey.isEmpty {
            request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        }

        var body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ]
        ]

        // OpenAI GPT-6 models require `max_completion_tokens` and default reasoning temperature.
        if provider == .openai {
            body["max_completion_tokens"] = maxTokens
        } else {
            body["max_tokens"] = maxTokens
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let data = try await sendRequest(request, redactSecret: apiKey)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = root["choices"] as? [[String: Any]],
              let first = choices.first,
              let message = first["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIAdvisorError.malformedResponse("Missing choices[0].message.content.")
        }
        return content
    }

    private static func sendRequest(_ request: URLRequest, redactSecret: String?) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw AIAdvisorError.malformedResponse("Non-HTTP response received.")
        }
        guard (200..<300).contains(http.statusCode) else {
            var snippet = extractErrorMessage(from: data)
            if let secret = redactSecret, !secret.isEmpty {
                snippet = snippet.replacingOccurrences(of: secret, with: "[redacted]")
            }
            if snippet.count > 220 {
                snippet = String(snippet.prefix(217)) + "..."
            }
            throw AIAdvisorError.httpStatus(http.statusCode, snippet)
        }
        return data
    }

    private static func extractErrorMessage(from data: Data) -> String {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return ""
        }
        if let err = obj["error"] as? [String: Any], let msg = err["message"] as? String {
            return msg
        }
        if let errStr = obj["error"] as? String {
            return errStr
        }
        if let msg = obj["message"] as? String {
            return msg
        }
        return ""
    }
}
