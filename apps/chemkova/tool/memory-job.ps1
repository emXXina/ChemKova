# SPDX-FileCopyrightText: 2026 M. Pauline Peters
# SPDX-License-Identifier: GPL-3.0-or-later

<#
Windows job objects that limit how much memory programs may take, loaded by
capped.ps1 and claude-capped.ps1. The kernel enforces the limit as memory is
asked for, so a process in an endless loop fails at its limit instead of
taking all the PC has, as one did on 2026-12-19, and no watchdog has to
look in time.
#>

Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;

public static class MemoryJob
{
    [StructLayout(LayoutKind.Sequential)]
    struct BasicLimits
    {
        public long PerProcessUserTimeLimit;
        public long PerJobUserTimeLimit;
        public uint LimitFlags;
        public UIntPtr MinimumWorkingSetSize;
        public UIntPtr MaximumWorkingSetSize;
        public uint ActiveProcessLimit;
        public UIntPtr Affinity;
        public uint PriorityClass;
        public uint SchedulingClass;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct IoCounters
    {
        public ulong ReadOperations, WriteOperations, OtherOperations;
        public ulong ReadBytes, WriteBytes, OtherBytes;
    }

    [StructLayout(LayoutKind.Sequential)]
    struct ExtendedLimits
    {
        public BasicLimits Basic;
        public IoCounters Io;
        public UIntPtr ProcessMemoryLimit;
        public UIntPtr JobMemoryLimit;
        public UIntPtr PeakProcessMemoryUsed;
        public UIntPtr PeakJobMemoryUsed;
    }

    const int ExtendedLimitInformation = 9;
    const uint LimitProcessMemory = 0x100;
    const uint LimitJobMemory = 0x200;
    const uint KillOnJobClose = 0x2000;

    [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
    static extern IntPtr CreateJobObjectW(IntPtr attributes, string name);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool SetInformationJobObject(
        IntPtr job, int infoClass, ref ExtendedLimits info, uint length);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool QueryInformationJobObject(
        IntPtr job, int infoClass, ref ExtendedLimits info, uint length,
        IntPtr returned);

    [DllImport("kernel32.dll", SetLastError = true)]
    static extern bool AssignProcessToJobObject(IntPtr job, IntPtr process);

    [DllImport("kernel32.dll")]
    static extern IntPtr GetCurrentProcess();

    // Puts this process, and so all it starts from now on, into a job with
    // these limits in bytes, 0 for none. A named job is shared by all that
    // enter it under that name, and the total counts them together.
    public static IntPtr Enter(
        string name, ulong perProcess, ulong total, bool killOnClose)
    {
        IntPtr job = CreateJobObjectW(IntPtr.Zero, name);
        if (job == IntPtr.Zero) throw new Win32Exception();
        ExtendedLimits info = new ExtendedLimits();
        if (perProcess > 0)
        {
            info.Basic.LimitFlags |= LimitProcessMemory;
            info.ProcessMemoryLimit = (UIntPtr)perProcess;
        }
        if (total > 0)
        {
            info.Basic.LimitFlags |= LimitJobMemory;
            info.JobMemoryLimit = (UIntPtr)total;
        }
        if (killOnClose) info.Basic.LimitFlags |= KillOnJobClose;
        uint size = (uint)Marshal.SizeOf(typeof(ExtendedLimits));
        if (!SetInformationJobObject(job, ExtendedLimitInformation, ref info, size))
            throw new Win32Exception();
        if (!AssignProcessToJobObject(job, GetCurrentProcess()))
            throw new Win32Exception();
        return job;
    }

    // The limits of the job this process is in, for each process and for
    // all together, in bytes, 0 where there's none.
    public static ulong[] CurrentLimits()
    {
        ExtendedLimits info = new ExtendedLimits();
        uint size = (uint)Marshal.SizeOf(typeof(ExtendedLimits));
        if (!QueryInformationJobObject(
                IntPtr.Zero, ExtendedLimitInformation, ref info, size, IntPtr.Zero))
            return new ulong[] { 0, 0 };
        return new ulong[]
        {
            (info.Basic.LimitFlags & LimitProcessMemory) != 0
                ? (ulong)info.ProcessMemoryLimit : 0,
            (info.Basic.LimitFlags & LimitJobMemory) != 0
                ? (ulong)info.JobMemoryLimit : 0,
        };
    }

    // The most any one process in the job has taken so far, in bytes.
    public static ulong PeakProcessMemory(IntPtr job)
    {
        ExtendedLimits info = new ExtendedLimits();
        uint size = (uint)Marshal.SizeOf(typeof(ExtendedLimits));
        if (!QueryInformationJobObject(
                job, ExtendedLimitInformation, ref info, size, IntPtr.Zero))
            throw new Win32Exception();
        return (ulong)info.PeakProcessMemoryUsed;
    }
}
'@
