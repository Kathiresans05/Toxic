import React, { useState, useEffect } from 'react';
import { Settings, Save, CheckCircle2, Shield, Database, Radio, Bell, Wallet, Plus, Trash2 } from 'lucide-react';
import { PlatformSettingItem, RechargePackItem } from '../types';
import { api } from '../services/api';

export const SettingsView: React.FC = () => {
  const [settings, setSettings] = useState<PlatformSettingItem[]>([]);
  const [supportEmail, setSupportEmail] = useState<string>('support@expertapp.com');
  const [autoApproveKyc, setAutoApproveKyc] = useState<boolean>(false);
  const [isSaving, setIsSaving] = useState<boolean>(false);
  const [successMsg, setSuccessMsg] = useState<string | null>(null);
  const [packs, setPacks] = useState<RechargePackItem[]>([]);
  const [newAmount, setNewAmount] = useState<string>('');
  const [newBonus, setNewBonus] = useState<string>('0');
  const [newPopular, setNewPopular] = useState<boolean>(false);
  const [packsLoading, setPacksLoading] = useState<boolean>(false);

  const loadSettings = async () => {
    try {
      const data = await api.getSettings();
      setSettings(data);
      data.forEach((s) => {
        if (s.key === 'support_email') setSupportEmail(s.value);
        if (s.key === 'auto_approve_kyc') setAutoApproveKyc(s.value === 'true');
      });
    } catch (err) {
      console.error('Failed to load settings:', err);
    }
  };

  const loadPacks = async () => {
    setPacksLoading(true);
    try {
      const data = await api.getRechargePacks();
      setPacks(data);
    } catch (err) {
      console.error('Failed to load recharge packs:', err);
    } finally {
      setPacksLoading(false);
    }
  };

  useEffect(() => {
    loadSettings();
    loadPacks();
  }, []);

  const handleAddPack = async () => {
    const amount = Number(newAmount);
    const bonusPercent = Number(newBonus || '0');
    if (!amount || amount <= 0) {
      alert('Enter a valid amount greater than 0');
      return;
    }
    if (bonusPercent < 0 || bonusPercent > 100) {
      alert('Bonus % must be between 0 and 100');
      return;
    }
    try {
      await api.createRechargePack({
        amount,
        bonusPercent,
        popular: newPopular,
        active: true,
        sortOrder: packs.length + 1,
      });
      setNewAmount('');
      setNewBonus('0');
      setNewPopular(false);
      setSuccessMsg('Recharge pack added successfully.');
      loadPacks();
    } catch (err: any) {
      alert(`Failed to add pack: ${err.message || 'Unknown error'}`);
    }
  };

  const handleUpdatePack = async (pack: RechargePackItem, updates: Partial<Omit<RechargePackItem, 'id'>>) => {
    try {
      await api.updateRechargePack(pack.id, updates);
      setSuccessMsg('Recharge pack updated.');
      loadPacks();
    } catch (err: any) {
      alert(`Update failed: ${err.message || 'Unknown error'}`);
    }
  };

  const handleDeletePack = async (id: string) => {
    if (!confirm('Delete this recharge pack?')) return;
    try {
      await api.deleteRechargePack(id);
      setSuccessMsg('Recharge pack deleted.');
      loadPacks();
    } catch (err: any) {
      alert(`Delete failed: ${err.message || 'Unknown error'}`);
    }
  };

  const handleSave = async (e: React.FormEvent) => {
    e.preventDefault();
    setIsSaving(true);
    setSuccessMsg(null);

    try {
      await Promise.all([
        api.updateSetting('support_email', supportEmail),
        api.updateSetting('auto_approve_kyc', String(autoApproveKyc)),
      ]);
      setSuccessMsg('Platform settings saved successfully.');
      loadSettings();
    } catch (err: any) {
      alert(`Save failed: ${err.message || 'Unknown error'}`);
    } finally {
      setIsSaving(false);
    }
  };

  return (
    <div className="max-w-3xl space-y-6">
      {successMsg && (
        <div className="p-4 rounded-xl bg-emerald-50 border border-emerald-200 text-emerald-800 text-xs flex items-center gap-2">
          <CheckCircle2 className="w-4 h-4 text-emerald-600 shrink-0" />
          <span>{successMsg}</span>
        </div>
      )}

      {/* General Platform Settings Form */}
      <form onSubmit={handleSave} className="bg-white border border-slate-200 rounded-xl p-6 shadow-2xs space-y-6">
        <div className="border-b border-slate-100 pb-4">
          <h2 className="text-base font-bold text-slate-900">Platform Configuration & Compliance</h2>
          <p className="text-xs text-slate-500 mt-0.5">Global operational defaults for ToxicFrnd</p>
        </div>

        <div className="space-y-4">
          <div>
            <label className="block text-xs font-semibold text-slate-700 mb-1">
              Public Support & Billing Email
            </label>
            <input
              type="email"
              value={supportEmail}
              onChange={(e) => setSupportEmail(e.target.value)}
              className="w-full max-w-md px-3.5 py-2 bg-slate-50 border border-slate-200 rounded-lg text-xs text-slate-900 focus:outline-none focus:ring-1 focus:ring-blue-500"
            />
            <p className="text-[11px] text-slate-400 mt-1">Displayed in mobile apps for customer invoices & dispute inquiries.</p>
          </div>

          <div className="pt-4 border-t border-slate-100">
            <h3 className="text-xs font-bold text-slate-800 uppercase tracking-wider mb-2">
              Creator Verification Policy
            </h3>
            <label className="flex items-start gap-3 cursor-pointer p-3 rounded-lg border border-slate-200 hover:bg-slate-50/50">
              <input
                type="checkbox"
                checked={autoApproveKyc}
                onChange={(e) => setAutoApproveKyc(e.target.checked)}
                className="mt-0.5 h-4 w-4 rounded border-slate-300 text-blue-600 focus:ring-blue-500"
              />
              <div>
                <div className="text-xs font-semibold text-slate-900">Automatic KYC Document Approval</div>
                <div className="text-[11px] text-slate-500 leading-relaxed">
                  When enabled, creators can begin accepting voice and video consultations immediately upon document upload without manual admin sign-off. (Recommended disabled for compliance).
                </div>
              </div>
            </label>
          </div>
        </div>

        <div className="pt-4 border-t border-slate-100 flex items-center justify-end">
          <button
            type="submit"
            disabled={isSaving}
            className="px-4 py-2 bg-blue-600 hover:bg-blue-700 text-white text-xs font-semibold rounded-lg shadow-2xs flex items-center gap-1.5 transition-colors disabled:opacity-50"
          >
            <Save className="w-3.5 h-3.5" />
            Save Configuration
          </button>
        </div>
      </form>

      {/* Wallet Recharge Packs & Bonus % Manager */}
      <div className="bg-white border border-slate-200 rounded-xl p-6 shadow-2xs space-y-4">
        <div className="border-b border-slate-100 pb-3 flex items-center justify-between">
          <div>
            <h3 className="text-sm font-bold text-slate-900 flex items-center gap-2">
              <Wallet className="w-4 h-4 text-emerald-600" /> Wallet Recharge Packs & Bonus %
            </h3>
            <p className="text-[11px] text-slate-500 mt-0.5">
              Changes immediately apply to the Customer App Wallet screen and Razorpay bonus crediting.
            </p>
          </div>
        </div>

        {/* Add New Pack */}
        <div className="grid grid-cols-1 sm:grid-cols-4 gap-3 items-end bg-slate-50 p-3 rounded-lg border border-slate-200">
          <div>
            <label className="block text-[11px] font-semibold text-slate-700 mb-1">Amount (₹)</label>
            <input
              type="number"
              min="1"
              value={newAmount}
              onChange={(e) => setNewAmount(e.target.value)}
              placeholder="e.g. 500"
              className="w-full px-3 py-1.5 bg-white border border-slate-200 rounded-lg text-xs text-slate-900"
            />
          </div>
          <div>
            <label className="block text-[11px] font-semibold text-slate-700 mb-1">Bonus (%)</label>
            <input
              type="number"
              min="0"
              max="100"
              step="0.5"
              value={newBonus}
              onChange={(e) => setNewBonus(e.target.value)}
              placeholder="e.g. 10"
              className="w-full px-3 py-1.5 bg-white border border-slate-200 rounded-lg text-xs text-slate-900"
            />
          </div>
          <label className="flex items-center gap-2 text-xs text-slate-700 pb-1.5 cursor-pointer">
            <input
              type="checkbox"
              checked={newPopular}
              onChange={(e) => setNewPopular(e.target.checked)}
              className="rounded border-slate-300 text-emerald-600"
            />
            Mark Popular
          </label>
          <button
            type="button"
            onClick={handleAddPack}
            className="px-3 py-1.5 bg-emerald-600 hover:bg-emerald-700 text-white text-xs font-semibold rounded-lg flex items-center justify-center gap-1"
          >
            <Plus className="w-3.5 h-3.5" /> Add Pack
          </button>
        </div>

        {/* Pack List */}
        {packsLoading ? (
          <div className="text-xs text-slate-400 py-4 text-center">Loading recharge packs...</div>
        ) : (
          <div className="overflow-x-auto">
            <table className="w-full text-xs">
              <thead>
                <tr className="text-left text-slate-500 border-b border-slate-100">
                  <th className="py-2 pr-3">Pay Amount (₹)</th>
                  <th className="py-2 pr-3">Bonus (%)</th>
                  <th className="py-2 pr-3">Total Credited</th>
                  <th className="py-2 pr-3">Popular</th>
                  <th className="py-2 pr-3">Active</th>
                  <th className="py-2 text-right">Actions</th>
                </tr>
              </thead>
              <tbody className="divide-y divide-slate-100">
                {packs.map((pack) => {
                  const totalCredit = pack.amount + (pack.amount * pack.bonusPercent) / 100;
                  return (
                    <tr key={pack.id}>
                      <td className="py-2.5 pr-3">
                        <input
                          type="number"
                          min="1"
                          defaultValue={pack.amount}
                          onBlur={(e) => {
                            const val = Number(e.target.value);
                            if (val > 0 && val !== pack.amount) {
                              handleUpdatePack(pack, { amount: val });
                            }
                          }}
                          className="w-24 px-2 py-1 border border-slate-200 rounded text-slate-900 bg-slate-50"
                        />
                      </td>
                      <td className="py-2.5 pr-3">
                        <input
                          type="number"
                          min="0"
                          max="100"
                          step="0.5"
                          defaultValue={pack.bonusPercent}
                          onBlur={(e) => {
                            const val = Number(e.target.value);
                            if (val >= 0 && val <= 100 && val !== pack.bonusPercent) {
                              handleUpdatePack(pack, { bonusPercent: val });
                            }
                          }}
                          className="w-20 px-2 py-1 border border-slate-200 rounded text-slate-900 bg-slate-50"
                        />
                      </td>
                      <td className="py-2.5 pr-3 font-semibold text-emerald-700">
                        ₹{totalCredit.toFixed(2)}
                      </td>
                      <td className="py-2.5 pr-3">
                        <input
                          type="checkbox"
                          checked={pack.popular}
                          onChange={(e) => handleUpdatePack(pack, { popular: e.target.checked })}
                          className="rounded border-slate-300 text-emerald-600"
                        />
                      </td>
                      <td className="py-2.5 pr-3">
                        <input
                          type="checkbox"
                          checked={pack.active}
                          onChange={(e) => handleUpdatePack(pack, { active: e.target.checked })}
                          className="rounded border-slate-300 text-blue-600"
                        />
                      </td>
                      <td className="py-2.5 text-right">
                        <button
                          type="button"
                          onClick={() => handleDeletePack(pack.id)}
                          className="p-1.5 text-rose-500 hover:bg-rose-50 rounded-lg"
                          title="Delete pack"
                        >
                          <Trash2 className="w-3.5 h-3.5" />
                        </button>
                      </td>
                    </tr>
                  );
                })}
              </tbody>
            </table>
          </div>
        )}
      </div>

      {/* Infrastructure Telemetry Info */}
      <div className="bg-white border border-slate-200 rounded-xl p-6 shadow-2xs space-y-4">
        <h3 className="text-sm font-bold text-slate-900 border-b border-slate-100 pb-3 flex items-center gap-2">
          <Database className="w-4 h-4 text-blue-600" /> Infrastructure & Telemetry Stack
        </h3>

        <div className="grid grid-cols-1 sm:grid-cols-2 gap-3 text-xs">
          <div className="p-3 rounded-lg bg-slate-50 border border-slate-200">
            <span className="text-slate-500 block">Primary Database</span>
            <span className="font-semibold text-slate-900 font-mono">PostgreSQL 18 (expert_db)</span>
          </div>

          <div className="p-3 rounded-lg bg-slate-50 border border-slate-200">
            <span className="text-slate-500 block">Backend Framework</span>
            <span className="font-semibold text-slate-900 font-mono">Spring Boot 3.2.4 + Java 17</span>
          </div>

          <div className="p-3 rounded-lg bg-slate-50 border border-slate-200">
            <span className="text-slate-500 block">RTC Audio/Video Provider</span>
            <span className="font-semibold text-slate-900 font-mono">Agora RTC Engine (agora_token)</span>
          </div>

          <div className="p-3 rounded-lg bg-slate-50 border border-slate-200">
            <span className="text-slate-500 block">Payment Gateways</span>
            <span className="font-semibold text-slate-900 font-mono">Razorpay & Cashfree Webhooks</span>
          </div>
        </div>
      </div>
    </div>
  );
};
