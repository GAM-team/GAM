#!/usr/bin/env python3
# -*- coding: utf-8 -*-
#
# GAM7
#
# Copyright 2026 GAM team, All Rights Reserved.
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.

# Enable 3.15 lazy loading without syntax errors in 3.10–3.14
# disabled for now to workaround https://github.com/GAM-team/GAM/issues/2012
import sys
#if hasattr(sys, "set_lazy_imports"):
#  sys.set_lazy_imports("all")

import multiprocessing
#import platform

import gam

def main():
  gam.initializeLogging()
  # Only what was typed is checked, never the values that csv substitutes into a command
  badArg = gam.findCurlyQuotedArgument(sys.argv[1:])
  if badArg is not None:
    sys.stderr.write(f'{gam.ERROR_PREFIX}{gam.Msg.CURLY_QUOTES.format(badArg)}\n')
    sys.exit(gam.USAGE_ERROR_RC)
  rc = gam.ProcessGAMCommand(sys.argv)
  try:
    sys.stdout.flush()
  except (IOError, ValueError):
    pass
  sys.exit(rc)

# Run from command line
if __name__ == '__main__':
  if getattr(sys, 'frozen', False): # we're frozen:
    multiprocessing.freeze_support()
  #if platform.system() == 'Linux':
    # set explictly since it's not default in Python < 3.14, forkserver should
    # be safer than fork and less likely to see bulk command hangs.
    #multiprocessing.set_start_method('forkserver')
  #else:
  
  # Python 3.14.4 and PyInstaller 6.19.0 don't play nice with forkserver
  # on Linux. For the time being use spawn everywhere.
  multiprocessing.set_start_method('spawn')
  main()
