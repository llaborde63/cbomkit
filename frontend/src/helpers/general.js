import { model, ErrorStatus } from "@/model.js";

export function getTitle() {
  return String(process.env.VUE_APP_TITLE || 'CBOM Service');
}

export function isViewerOnly() {
  return String(process.env.VUE_APP_VIEWER_ONLY) === "true";
}

export function capitalizeFirstLetter(string) {
  return string.charAt(0).toUpperCase() + string.slice(1);
}

// Format a big number using K for thousands and M for millions
export function numberFormatter(num) {
  if (Math.abs(num) > 999) {
    if (Math.abs(num) > 999999) {
      return Math.sign(num) * (Math.abs(num) / 1000000).toFixed(1) + "M";
    } else {
      return Math.sign(num) * (Math.abs(num) / 1000).toFixed(1) + "K";
    }
  } else {
    return Math.sign(num) * Math.abs(num);
  }
}

// Format a number in miliseconds to a human readable format like '7m 32s'
export function formatSeconds(seconds) {
  if (seconds < 0) {
    return "Invalid input";
  }

  // Calculate seconds and minutes
  let minutes = Math.floor(seconds / 60);

  // Format the result
  if (minutes > 0) {
    return `${minutes}m ${seconds % 60}s`;
  } else {
    // Prevent displaying a time of 0s
    if (seconds === 0) {
      return "1s";
    }
    return `${seconds}s`;
  }
}

export function openGitRepo(gitUrl) {
  window.open(gitUrl, "_blank", "noreferrer");
}

export function canOpenOnline() {
  let gitUrl = model.codeOrigin.gitUrl;
  let branch = model.codeOrigin.revision;
  let commitID = model.codeOrigin.commitID;

  if (gitUrl === undefined || gitUrl === null) {
    return false;
  }

  /* You need either the branch or (preferably) the commit ID to open the code online */
  if ((branch === undefined || branch === null) &&
      (commitID === undefined || commitID === null)) {
    return false;
  }

  return true;
}

export const GitProvider = {
  GitHub: "github",
  GitLab: "gitlab",
  Bitbucket: "bitbucket",
  BitbucketServer: "bitbucket-server",
};

// Determines the hosting service to build a code link for.
// An explicit override (set via the "Specify the code origin" prompt) takes precedence over auto-detection,
// since self-hosted/enterprise instances use custom domains that can't always be guessed from the URL.
function detectGitProvider(gitUrl) {
  if (model.codeOrigin.provider) {
    return model.codeOrigin.provider;
  }
  const lowerUrl = gitUrl.toLowerCase();
  if (lowerUrl.includes("gitlab")) {
    return GitProvider.GitLab;
  } else if (lowerUrl.includes("bitbucket")) {
    return GitProvider.Bitbucket;
  } else if (lowerUrl.includes("github")) {
    return GitProvider.GitHub;
  }
  return null;
}

// Returns the code link of a component.
// When specyfing a positive `numberOfLinesBeforeAfter`, you get a code link for the corresponding code block
export function getCodeLink(component, numberOfLinesBeforeAfter = 0) {
  if (!canOpenOnline()) {
    return;
  }

  let gitUrl = model.codeOrigin.gitUrl;
  let branch = model.codeOrigin.revision;
  let commitID = model.codeOrigin.commitID;

  const occurrences = component.evidence.occurrences;
  if (occurrences.length === 1) {
    const firstEntry = occurrences[0];
    const filePath = firstEntry.location;
    const lineNumber = firstEntry.line;

    // Check if commitID is present, otherwise use the branch
    const versionIdentifier = commitID ? commitID : branch;

    // Calculate the start and end lines using numberOfLinesBeforeAfter
    const startLine = Math.max(1, lineNumber - numberOfLinesBeforeAfter); // Ensure startLine is >= 1
    const endLine = lineNumber + numberOfLinesBeforeAfter;

    switch (detectGitProvider(gitUrl)) {
      case GitProvider.GitHub:
        // Line ranges are specified with #Lstart-Lend
        return `${gitUrl}/blob/${versionIdentifier}/${filePath}#L${startLine}-L${endLine}`;
      case GitProvider.GitLab:
        // Line ranges are specified with #Lstart-Lend
        return `${gitUrl}/-/blob/${versionIdentifier}/${filePath}#L${startLine}-L${endLine}`;
      case GitProvider.Bitbucket:
        // Line ranges are specified with #lines-start:end
        return `${gitUrl}/src/${versionIdentifier}/${filePath}#lines-${startLine}:${endLine}`;
      case GitProvider.BitbucketServer:
        // Bitbucket Server/Data Center: gitUrl is expected to be the repo's "browse" base URL
        return `${gitUrl}/browse/${filePath}?at=${encodeURIComponent(versionIdentifier)}#${startLine}-${endLine}`;
      default:
        // The hosting service could not be determined; the caller is responsible for notifying the user
        return;
    }
  } else {
    console.error(
      "More than one context was found in the cryptoProperties of the component"
    );
    model.addError(""); // Displays an unknown error
  }
}

export function openOnline(component) {
  let codeUrl = getCodeLink(component)
  if (codeUrl) {
    window.open(codeUrl, "_blank", "noreferrer");
  } else if (canOpenOnline()) {
    // We had enough info to build a link but the hosting service couldn't be determined
    model.addError(ErrorStatus.UnsupportedGitHost);
  }
}

export function limitString(str, limit) {
  if (str.length <= limit) {
    return str;
  }
  return str.slice(0, limit) + '...';
}

