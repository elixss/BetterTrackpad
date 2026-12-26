# Security Policy

## Supported Versions

Only the latest release gets security updates. Please update before you report a problem.

| Version        | Supported          |
| -------------- | ------------------ |
| Latest release | :white_check_mark: |
| Older versions | :x:                |

## Reporting a Vulnerability

Please don't open a public issue for security problems.

Report them privately instead: open the **Security** tab of this repository and click **Report a vulnerability**. Only the maintainers can see your report.

Please include:

- your versions of Better Trackpad and macOS
- the steps to reproduce the problem
- what an attacker could do with it

This is a small project maintained in our free time. We read every report and will reply as soon as we can. If we confirm the problem, we'll fix it in a new release and credit you if you'd like. If we don't consider it a vulnerability, we'll tell you why.

## What Matters Most

Better Trackpad uses Accessibility access and can run actions on your Mac. We're especially interested in ways to:

- run actions or terminal commands without the user's consent, for example through an imported preset
- control the app through the agent interface (MCP) while it is turned off
- read what the user types or send data off the Mac
- tamper with a release or its signature
