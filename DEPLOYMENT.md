# Deployment Guide

This document provides all the details required to deploy the stack — including prerequisites, setup steps, troubleshooting, and rollback procedures.

# Troubleshooting
| Issue                                            | Possible Cause                                       | Solution                                                                        |
| ------------------------------------------------ | ---------------------------------------------------- | ------------------------------------------------------------------------------- |
| **1. Deployment fails with “bind: address already in use”** | The data_app port is already in use | Change `APP_PORT` in `bin/config.env` and retry                  |
