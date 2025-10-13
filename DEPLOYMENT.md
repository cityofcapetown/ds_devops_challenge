# Deployment Guide

This document provides all the details required to deploy the stack — including prerequisites, setup steps, troubleshooting, and rollback procedures.

## Prerequisites
Before deploying this stack, ensure your system meets the following requirements:
System Requirements

Operating System: Ubuntu 20.04+ or similar Linux distribution
Network: Internet access for pulling Docker images

Required Software

Docker CE: Version 20.10 or higher
Bash: Version 4.0 or higher (POSIX 1003.1 compliant)
Git: For cloning the repository


# Troubleshooting
| Issue                                            | Possible Cause                                       | Solution                                                                        |
| ------------------------------------------------ | ---------------------------------------------------- | ------------------------------------------------------------------------------- |
| **1. Deployment fails with “bind: address already in use”** | The data_app port is already in use | Change `APP_PORT` in `bin/config.env` and retry                  |


